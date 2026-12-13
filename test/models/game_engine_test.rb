require "test_helper"

class GameEngineTest < ActiveSupport::TestCase
  # Mafia's words, which these assertions were written in (a werewolf
  # game's are checked in RolesTest).
  def build_game(*role_keys, **game_attrs)
    game_attrs = { flavor: "mafia" }.merge(game_attrs)
    account = User.create!(email: "gm#{SecureRandom.hex(4)}@example.com", password: "password123", first_name: "Gus")
    game = account.games.create!(name: "Test", status: :night, day_number: 1, **game_attrs)
    role_keys.each_with_index do |key, index|
      game.players.create!(name: "P#{index + 1}", seat_number: index + 1, role_key: key)
    end
    game
  end

  def player(game, role_key, index = 0)
    game.players.where(role_key: role_key)[index]
  end

  # NightResolver takes per-actor target hashes for independent roles
  # (the Doctor); nearly every test runs a single holder, so this sugar
  # keys a flat target by the sole living holder. Pass the real nested
  # hash to exercise multi-holder behavior.
  def resolve_night!(game, targets = {})
    targets = targets.to_h do |key, value|
      actor = game.players.alive.find_by(role_key: key)
      next [ key, value ] unless Roles::REGISTRY.fetch(key).independent_actors? && actor && !value.is_a?(Hash)

      [ key, { actor.id.to_s => value } ]
    end
    NightResolver.new(game).resolve!(targets)
  end

  # --- Night resolution ---

  test "mafia kill lands when unprotected" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")

    resolve_night!(game, "mafia" => victim.id.to_s, "doctor" => player(game, "townsperson", 1).id.to_s)

    assert_not victim.reload.alive?
    assert_equal "night_kill", victim.eliminated_how
    assert_equal 1, victim.eliminated_on_day
    assert game.reload.dawn?
    assert game.game_events.public_events.exists?(event_type: "player_died")
  end

  test "doctor save prevents the kill" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson", "townsperson")
    target = player(game, "townsperson")

    resolve_night!(game, "mafia" => target.id.to_s, "doctor" => target.id.to_s)

    assert target.reload.alive?
    assert game.reload.dawn?
    assert game.game_events.public_events.exists?(event_type: "player_saved")
  end

  test "a save is the GM's to announce: the public news reads like a quiet night" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson", "townsperson")
    target = player(game, "townsperson")

    resolve_night!(game, "mafia" => target.id.to_s, "doctor" => target.id.to_s)

    public_news = game.game_events.public_events.where(day_number: 1, phase: "night").map(&:description)
    assert_includes public_news, game.t("events.quiet_night")
    assert public_news.none? { |text| text.include?(target.name) || text =~ /lucky|protect|saved/i }, public_news.inspect

    saved = game.game_events.where(event_type: "saved")
    assert_equal [ false ], saved.map(&:public)
    assert_equal [ game.t("events.saved_private", name: target.name) ], saved.map(&:description)

    # Undoing the night takes the private note with it.
    PhaseReopener.new(game).reopen!
    assert_not game.game_events.exists?(event_type: "saved")
  end

  test "doctors act independently: each protects their own target" do
    game = build_game("mafia", "doctor", "doctor", "townsperson", "townsperson", "townsperson")
    doc1, doc2 = game.players.where(role_key: "doctor").to_a
    town1 = player(game, "townsperson")

    NightResolver.new(game).resolve!(
      "mafia" => town1.id.to_s,
      "doctor" => { doc1.id.to_s => town1.id.to_s, doc2.id.to_s => doc1.id.to_s }
    )

    assert town1.reload.alive?, "the first doctor's protection blocks the kill"
    protects = game.night_actions.where(action_type: "protect").order(:id)
    assert_equal [ [ doc1.id, town1.id ], [ doc2.id, doc1.id ] ],
      protects.map { |action| [ action.actor_player_id, action.target_player_id ] }
    assert game.game_events.public_events.exists?(event_type: "player_saved")
  end

  test "no kill target means a quiet night" do
    game = build_game("mafia", "townsperson", "townsperson")

    resolve_night!(game, "mafia" => "")

    assert_equal 3, game.players.alive.count
    assert game.game_events.public_events.exists?(event_type: "quiet_night")
  end

  test "public death announcement hides role unless role_reveal is on_death" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson")
    victim = player(game, "doctor")
    resolve_night!(game, "mafia" => victim.id.to_s, "doctor" => player(game, "townsperson").id.to_s)
    death = game.game_events.public_events.find_by(event_type: "player_died")
    assert_no_match(/Doctor/, death.description)

    game = build_game("mafia", "doctor", "townsperson", "townsperson", role_reveal: :on_death)
    victim = player(game, "doctor")
    resolve_night!(game, "mafia" => victim.id.to_s, "doctor" => player(game, "townsperson").id.to_s)
    death = game.game_events.public_events.find_by(event_type: "player_died")
    assert_match(/Doctor/, death.description)
  end

  test "mafia reaching parity at night wins at the dawn advance, not before" do
    game = build_game("mafia", "mafia", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")

    resolve_night!(game, "mafia" => victim.id.to_s)

    assert game.reload.dawn?, "the GM announces before the win goes public"
    assert_not game.game_events.exists?(event_type: "game_ended")

    GameOutcome.check!(game)

    assert game.reload.completed?
    assert_equal "mafia", game.winning_team
    assert game.game_events.public_events.exists?(event_type: "game_ended")
  end

  test "night resolution records night actions" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson")
    victim = player(game, "townsperson")

    resolve_night!(game, "mafia" => victim.id.to_s, "doctor" => "")

    kill = game.night_actions.find_by(action_type: "kill")
    assert_equal victim, kill.target_player
    assert_equal "mafia", kill.actor_player.role_key
    assert_nil game.night_actions.find_by(action_type: "protect").target_player
  end

  test "the action's actor is a random living holder of the role" do
    game = build_game("mafia", "mafia", "mafia", "townsperson", "townsperson", "townsperson", "townsperson")
    dead_mafia = player(game, "mafia")
    dead_mafia.eliminate!(how: "day_vote")
    victim = player(game, "townsperson")

    actors = 30.times.map do
      resolve_night!(game, "mafia" => victim.id.to_s)
      actor = game.night_actions.find_by(action_type: "kill").actor_player
      PhaseReopener.new(game).reopen!
      actor
    end

    living_mafia = game.players.alive.where(role_key: "mafia").to_a
    assert actors.all? { |actor| living_mafia.include?(actor) }, "a dead mafia must never act"
    assert_operator actors.uniq.size, :>, 1, "the actor varies across nights (2^-29 flake odds if not)"
  end

  # --- Investigator ---

  test "investigation is recorded for the GM log but has no consequences" do
    game = build_game("mafia", "investigator", "townsperson", "townsperson", "townsperson")
    suspect = player(game, "mafia")

    resolve_night!(game, "mafia" => "", "investigator" => suspect.id.to_s)

    investigation = game.night_actions.find_by(action_type: "investigate")
    assert_equal suspect, investigation.target_player
    assert_equal "investigator", investigation.actor_player.role_key
    assert_equal 5, game.players.alive.count
    assert game.game_events.public_events.exists?(event_type: "quiet_night")
    gm_summary = game.game_events.where(public: false).find_by("description LIKE ?", "%looked into%")
    assert_includes gm_summary.description, suspect.name
  end

  # --- Boxer ---

  test "punched player is marked during day and voting but not at dawn or the next day" do
    game = build_game("mafia", "boxer", "townsperson", "townsperson", "townsperson")
    punched = player(game, "townsperson")

    resolve_night!(game, "mafia" => "", "boxer" => punched.id.to_s)

    assert game.reload.dawn?
    assert_empty punched.status_effects, "effect stays hidden while the live page still shows night"

    game.update!(status: :day)
    assert_equal [ :silenced ], punched.status_effects
    assert_empty player(game, "boxer").status_effects

    game.update!(status: :voting)
    assert_equal [ :silenced ], punched.status_effects

    game.update!(status: :night, day_number: 2)
    assert_empty punched.status_effects, "the punch wears off after one day"
  end

  test "punch is logged GM-only and the night stays quiet" do
    game = build_game("mafia", "boxer", "townsperson", "townsperson", "townsperson")
    punched = player(game, "townsperson")

    resolve_night!(game, "mafia" => "", "boxer" => punched.id.to_s)

    punch = game.game_events.find_by(event_type: "player_punched")
    assert_includes punch.description, punched.name
    assert_not punch.public?, "the cause of a silence must stay hidden from the town"
    assert game.game_events.public_events.exists?(event_type: "quiet_night")
    assert_equal 5, game.players.alive.count
  end

  test "punching the night's kill victim announces nothing" do
    game = build_game("mafia", "boxer", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")

    resolve_night!(game, "mafia" => victim.id.to_s, "boxer" => victim.id.to_s)

    assert_not victim.reload.alive?
    assert_not game.game_events.exists?(event_type: "player_punched")
  end

  test "reopening the night clears the punch" do
    game = build_game("mafia", "boxer", "townsperson", "townsperson", "townsperson")
    punched = player(game, "townsperson")
    resolve_night!(game, "mafia" => "", "boxer" => punched.id.to_s)
    game.update!(status: :day)
    assert_equal [ :silenced ], punched.status_effects

    PhaseReopener.new(game).reopen!

    assert game.reload.night?
    game.update!(status: :day)
    assert_empty punched.reload.status_effects
  end

  # --- Grandma ---

  test "visiting grandma kills the visitor and cancels their action" do
    game = build_game("mafia", "grandma", "townsperson", "townsperson", "townsperson")
    mafia = player(game, "mafia")
    grandma = player(game, "grandma")

    resolve_night!(game, "mafia" => grandma.id.to_s)

    assert_not mafia.reload.alive?
    assert_equal "night_kill", mafia.eliminated_how
    assert grandma.reload.alive?
    assert game.game_events.exists?(event_type: "shotgun_fired")
    assert game.game_events.public_events.exists?(event_type: "player_died")
  end

  test "a doctor shot visiting grandma protects no one" do
    game = build_game("mafia", "doctor", "grandma", "townsperson", "townsperson")
    grandma = player(game, "grandma")

    # Doctor visits grandma (and dies); the mafia kill on grandma lands
    # because the shell is spent and the protection never happened.
    resolve_night!(game, "doctor" => grandma.id.to_s, "mafia" => grandma.id.to_s)

    assert_not player(game, "doctor").reload.alive?
    assert_not grandma.reload.alive?
  end

  test "the shotgun only fires once across nights" do
    game = build_game("mafia", "doctor", "grandma", "townsperson", "townsperson", "townsperson")
    grandma = player(game, "grandma")

    resolve_night!(game, "doctor" => grandma.id.to_s, "mafia" => "")
    assert_not player(game, "doctor").reload.alive?

    game.update!(status: :night, day_number: 2)
    resolve_night!(game, "mafia" => grandma.id.to_s)

    assert_not grandma.reload.alive?, "spent shotgun no longer stops visits"
    assert_equal "night_kill", grandma.eliminated_how
  end

  test "a protected visitor survives the shotgun but their action is still cancelled" do
    game = build_game("mafia", "doctor", "boxer", "grandma", "townsperson", "townsperson")
    boxer = player(game, "boxer")
    grandma = player(game, "grandma")

    resolve_night!(game,
      "doctor" => boxer.id.to_s, "boxer" => grandma.id.to_s, "mafia" => ""
    )

    assert boxer.reload.alive?
    assert game.game_events.exists?(event_type: "shotgun_fired")
    assert_not game.game_events.exists?(event_type: "player_punched")
  end

  test "reopening the night reloads the shotgun" do
    game = build_game("mafia", "grandma", "townsperson", "townsperson", "townsperson")
    mafia = player(game, "mafia")
    grandma = player(game, "grandma")
    resolve_night!(game, "mafia" => grandma.id.to_s)
    assert_not mafia.reload.alive?

    PhaseReopener.new(game).reopen!
    assert mafia.reload.alive?

    resolve_night!(game, "mafia" => grandma.id.to_s)

    assert_not mafia.reload.alive?, "the re-entered night fires the shotgun again"
    assert grandma.reload.alive?
  end

  # --- Bomb ---

  test "touching the bomb kills the visitor and the bomb and cancels the action" do
    game = build_game("mafia", "bomb", "townsperson", "townsperson", "townsperson")
    mafia = player(game, "mafia")
    bomb = player(game, "bomb")

    resolve_night!(game, "mafia" => bomb.id.to_s)

    assert_not mafia.reload.alive?
    assert_not bomb.reload.alive?
    assert_equal "night_kill", mafia.eliminated_how
    assert_equal "night_kill", bomb.eliminated_how
    assert game.game_events.exists?(event_type: "bomb_exploded")
    assert_equal 2, game.game_events.public_events.where(event_type: "player_died").count
  end

  test "a boxer punching the bomb dies and the punch never lands" do
    game = build_game("mafia", "boxer", "bomb", "townsperson", "townsperson")
    boxer = player(game, "boxer")
    bomb = player(game, "bomb")

    resolve_night!(game, "mafia" => "", "boxer" => bomb.id.to_s)

    assert_not boxer.reload.alive?
    assert_not bomb.reload.alive?
    assert_not game.game_events.exists?(event_type: "player_punched")
  end

  test "a doctor protecting the bomb touches it and explodes with it" do
    game = build_game("mafia", "doctor", "bomb", "townsperson", "townsperson")
    doctor = player(game, "doctor")
    bomb = player(game, "bomb")

    resolve_night!(game, "doctor" => bomb.id.to_s, "mafia" => "")

    assert_not doctor.reload.alive?
    assert_not bomb.reload.alive?
    assert game.game_events.exists?(event_type: "bomb_exploded")
  end

  test "a protected visitor survives the blast but the bomb still dies and the action is cancelled" do
    game = build_game("mafia", "doctor", "bomb", "townsperson", "townsperson")
    mafia = player(game, "mafia")
    bomb = player(game, "bomb")

    resolve_night!(game, "doctor" => mafia.id.to_s, "mafia" => bomb.id.to_s)

    assert mafia.reload.alive?
    assert_not bomb.reload.alive?
    assert game.game_events.exists?(event_type: "bomb_exploded")
  end

  test "a second visitor the same night finds only a crater" do
    game = build_game("mafia", "boxer", "bomb", "townsperson", "townsperson")
    boxer = player(game, "boxer")
    bomb = player(game, "bomb")

    # The mafia kill (priority 50) detonates the bomb; the boxer's punch
    # (priority 90) arrives at a dead bomb and fizzles harmlessly.
    resolve_night!(game, "mafia" => bomb.id.to_s, "boxer" => bomb.id.to_s)

    assert_not player(game, "mafia").reload.alive?
    assert_not bomb.reload.alive?
    assert boxer.reload.alive?, "the bomb only explodes once"
    assert_equal 1, game.game_events.where(event_type: "bomb_exploded").count
  end

  test "reopening the night revives both the bomb and its victim and re-arms it" do
    game = build_game("mafia", "bomb", "townsperson", "townsperson", "townsperson")
    mafia = player(game, "mafia")
    bomb = player(game, "bomb")
    resolve_night!(game, "mafia" => bomb.id.to_s)
    assert_not mafia.reload.alive?
    assert_not bomb.reload.alive?

    PhaseReopener.new(game).reopen!

    assert mafia.reload.alive?
    assert bomb.reload.alive?
    assert_not game.game_events.exists?(event_type: "bomb_exploded")

    resolve_night!(game, "mafia" => bomb.id.to_s)

    assert_not mafia.reload.alive?, "the re-entered night detonates the bomb again"
    assert_not bomb.reload.alive?
  end

  # --- Veteran ---

  test "mafia kill on the veteran fails and the attacker can't speak during day and voting" do
    game = build_game("mafia", "veteran", "townsperson", "townsperson", "townsperson")
    mafia = player(game, "mafia")
    veteran = player(game, "veteran")

    resolve_night!(game, "mafia" => veteran.id.to_s)

    assert veteran.reload.alive?
    assert_not game.game_events.exists?(event_type: "player_died")
    defense = game.game_events.find_by(event_type: "veteran_defense")
    assert_not defense.public?, "the cause of a silence must stay hidden from the town"

    assert game.reload.dawn?
    assert_empty mafia.status_effects, "effect stays hidden while the live page still shows night"

    game.update!(status: :day)
    assert_equal [ :silenced ], mafia.status_effects
    assert_empty veteran.status_effects

    game.update!(status: :voting)
    assert_equal [ :silenced ], mafia.status_effects

    game.update!(status: :night, day_number: 2)
    assert_empty mafia.status_effects, "the bruises heal after one day"
  end

  test "mafia kill on a non-veteran resolves normally with a veteran in play" do
    game = build_game("mafia", "veteran", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")

    resolve_night!(game, "mafia" => victim.id.to_s)

    assert_not victim.reload.alive?
    assert_not game.game_events.exists?(event_type: "veteran_defense")
    game.update!(status: :day)
    assert_empty player(game, "mafia").status_effects
  end

  test "doctor protecting the veteran changes nothing: no death, attacker still beaten" do
    game = build_game("mafia", "doctor", "veteran", "townsperson", "townsperson")
    veteran = player(game, "veteran")

    resolve_night!(game, "mafia" => veteran.id.to_s, "doctor" => veteran.id.to_s)

    assert veteran.reload.alive?
    assert_not game.game_events.exists?(event_type: "player_died")
    assert game.game_events.exists?(event_type: "veteran_defense")
    game.update!(status: :day)
    assert_equal [ :silenced ], player(game, "mafia").status_effects
  end

  test "the veteran has no defense against a day vote" do
    game = build_game("mafia", "veteran", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    veteran = player(game, "veteran")
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, veteran.id.to_s ] }
    ballots[veteran.id.to_s] = "abstain"

    VoteResolver.new(game).resolve!(ballots)

    assert_not veteran.reload.alive?
    assert_equal "day_vote", veteran.eliminated_how
  end

  test "reopening the night undoes the veteran's beating" do
    game = build_game("mafia", "veteran", "townsperson", "townsperson", "townsperson")
    mafia = player(game, "mafia")
    resolve_night!(game, "mafia" => player(game, "veteran").id.to_s)
    game.update!(status: :day)
    assert_equal [ :silenced ], mafia.status_effects

    PhaseReopener.new(game).reopen!

    assert game.reload.night?
    game.update!(status: :day)
    assert_empty mafia.reload.status_effects
  end

  # --- Vigilante ---

  test "vigilante shot kills the target like a normal night kill" do
    game = build_game("mafia", "vigilante", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")

    resolve_night!(game, "mafia" => "", "vigilante" => victim.id.to_s)

    assert_not victim.reload.alive?
    assert_equal "night_kill", victim.eliminated_how
    assert game.game_events.public_events.exists?(event_type: "player_died")
    shot = game.night_actions.find_by(action_type: "shoot")
    assert_equal victim, shot.target_player
    assert_equal "vigilante", shot.actor_player.role_key
  end

  test "doctor protection blocks the vigilante shot" do
    game = build_game("mafia", "doctor", "vigilante", "townsperson", "townsperson")
    target = player(game, "townsperson")

    resolve_night!(game, "mafia" => "", "doctor" => target.id.to_s, "vigilante" => target.id.to_s)

    assert target.reload.alive?
    assert game.game_events.public_events.exists?(event_type: "player_saved")

    game.update!(status: :night, day_number: 2)
    assert_not_includes game.active_night_roles, Roles::Vigilante, "a blocked shot still spends the bullet"
  end

  test "vigilante has exactly one bullet across nights" do
    game = build_game("mafia", "vigilante", "townsperson", "townsperson", "townsperson", "townsperson")
    first_victim = player(game, "townsperson")
    second_target = player(game, "townsperson", 1)

    resolve_night!(game, "mafia" => "", "vigilante" => first_victim.id.to_s)
    assert_not first_victim.reload.alive?

    game.update!(status: :night, day_number: 2)
    assert_not_includes game.active_night_roles, Roles::Vigilante,
      "spent vigilante is no longer prompted"

    resolve_night!(game, "mafia" => "", "vigilante" => second_target.id.to_s)

    assert second_target.reload.alive?, "a stale vigilante target is ignored"
    assert_not game.night_actions.exists?(day_number: 2, action_type: "shoot")
  end

  test "skipping a night keeps the bullet" do
    game = build_game("mafia", "vigilante", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")

    resolve_night!(game, "mafia" => "", "vigilante" => "")
    assert game.reload.dawn?

    game.update!(status: :night, day_number: 2)
    assert_includes game.active_night_roles, Roles::Vigilante

    resolve_night!(game, "mafia" => "", "vigilante" => victim.id.to_s)

    assert_not victim.reload.alive?
  end

  test "reopening the night refunds the bullet" do
    game = build_game("mafia", "vigilante", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")
    resolve_night!(game, "mafia" => "", "vigilante" => victim.id.to_s)
    assert_not victim.reload.alive?

    PhaseReopener.new(game).reopen!

    assert victim.reload.alive?
    assert game.reload.night?
    assert_includes game.active_night_roles, Roles::Vigilante

    resolve_night!(game, "mafia" => "", "vigilante" => victim.id.to_s)

    assert_not victim.reload.alive?, "the refunded bullet fires again"
  end

  test "shooting grandma gets the vigilante shot instead" do
    game = build_game("mafia", "vigilante", "grandma", "townsperson", "townsperson")
    vigilante = player(game, "vigilante")
    grandma = player(game, "grandma")

    resolve_night!(game, "mafia" => "", "vigilante" => grandma.id.to_s)

    assert_not vigilante.reload.alive?
    assert grandma.reload.alive?
    assert game.game_events.exists?(event_type: "shotgun_fired")
  end

  test "a grandma-cancelled shot still spends the bullet" do
    game = build_game("mafia", "doctor", "vigilante", "grandma", "townsperson", "townsperson")
    vigilante = player(game, "vigilante")
    grandma = player(game, "grandma")

    # The doctor protects the vigilante, who survives grandma's shotgun;
    # the shot was still cancelled and the recorded action spends the bullet.
    resolve_night!(game,
      "mafia" => "", "doctor" => vigilante.id.to_s, "vigilante" => grandma.id.to_s
    )

    assert vigilante.reload.alive?
    assert grandma.reload.alive?
    assert game.game_events.exists?(event_type: "shotgun_fired")

    game.update!(status: :night, day_number: 2)
    assert_not_includes game.active_night_roles, Roles::Vigilante
  end

  # --- Silencer ---

  test "silencing the doctor lets the mafia kill through" do
    game = build_game("mafia", "silencer", "doctor", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")

    resolve_night!(game,
      "silencer" => player(game, "doctor").id.to_s,
      "doctor" => victim.id.to_s,
      "mafia" => victim.id.to_s
    )

    assert_not victim.reload.alive?, "the cancelled protection lets the kill land"
    silenced = game.game_events.find_by(event_type: "action_silenced")
    assert_not silenced.public?, "the GM-only explanation stays private"
    assert_includes silenced.description, player(game, "doctor").name
  end

  test "silencing the mafia prevents the kill and the night stays quiet" do
    game = build_game("mafia", "silencer", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")

    resolve_night!(game,
      "silencer" => player(game, "mafia").id.to_s,
      "mafia" => victim.id.to_s
    )

    assert victim.reload.alive?
    assert game.game_events.public_events.exists?(event_type: "quiet_night")
    assert game.game_events.exists?(event_type: "action_silenced")
  end

  test "a silenced boxer doesn't punch" do
    game = build_game("mafia", "silencer", "boxer", "townsperson", "townsperson", "townsperson")
    target = player(game, "townsperson")

    resolve_night!(game,
      "silencer" => player(game, "boxer").id.to_s,
      "boxer" => target.id.to_s,
      "mafia" => ""
    )

    assert_not game.game_events.exists?(event_type: "player_punched")
    game.update!(status: :day)
    assert_empty target.status_effects
  end

  test "silencer visiting grandma dies and their silence never applies" do
    game = build_game("mafia", "silencer", "grandma", "townsperson", "townsperson", "townsperson")
    silencer = player(game, "silencer")

    resolve_night!(game,
      "silencer" => player(game, "grandma").id.to_s,
      "mafia" => ""
    )

    assert_not silencer.reload.alive?
    assert_equal "night_kill", silencer.eliminated_how
    assert player(game, "grandma").reload.alive?
    assert game.game_events.exists?(event_type: "shotgun_fired")
    assert_not game.game_events.exists?(event_type: "action_silenced"),
      "the cancelled silence never marks anyone"
  end

  test "the doctor saves a silencer shot by grandma; the shell is still spent" do
    game = build_game("mafia", "silencer", "doctor", "grandma", "townsperson", "townsperson")
    silencer = player(game, "silencer")

    resolve_night!(game,
      "silencer" => player(game, "grandma").id.to_s,
      "doctor" => silencer.id.to_s,
      "mafia" => ""
    )

    assert silencer.reload.alive?, "the shot fires before the protection resolves but must still respect it"
    assert game.game_events.exists?(event_type: "shotgun_fired"), "the shell is spent even on a saved visitor"
    assert game.game_events.public_events.exists?(event_type: "player_saved")
  end

  test "the doctor saves a silencer who touches the bomb before protections resolve" do
    game = build_game("mafia", "silencer", "doctor", "bomb", "townsperson", "townsperson")
    silencer = player(game, "silencer")
    bomb = player(game, "bomb")

    resolve_night!(game,
      "silencer" => bomb.id.to_s, "doctor" => silencer.id.to_s, "mafia" => ""
    )

    assert silencer.reload.alive?
    assert_not bomb.reload.alive?, "the bomb still dies in its own blast"
  end

  test "reopening the night undoes the silence" do
    game = build_game("mafia", "silencer", "doctor", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")
    doctor = player(game, "doctor")
    resolve_night!(game,
      "silencer" => doctor.id.to_s, "doctor" => victim.id.to_s, "mafia" => victim.id.to_s
    )
    assert_not victim.reload.alive?

    PhaseReopener.new(game).reopen!
    assert victim.reload.alive?
    assert_equal 3, game.night_actions.count, "the reopened night keeps its entries for the pre-filled form"

    resolve_night!(game,
      "silencer" => "", "doctor" => victim.id.to_s, "mafia" => victim.id.to_s
    )

    assert victim.reload.alive?, "the re-entered night's protection works again"
    assert game.game_events.public_events.exists?(event_type: "player_saved")
    assert_equal 3, game.night_actions.count, "resubmitting replaces the kept entries instead of duplicating them"
  end

  test "mafia parity and the town win count the silencer as mafia" do
    game = build_game("mafia", "silencer", "townsperson", "townsperson", "townsperson")
    assert_nil GameOutcome.winning_team(game)

    player(game, "mafia").eliminate!(how: "gm_override")
    assert_nil GameOutcome.winning_team(game), "a living silencer keeps the mafia in the game"

    player(game, "silencer").eliminate!(how: "gm_override")
    assert_equal "town", GameOutcome.winning_team(game)

    game = build_game("mafia", "silencer", "townsperson", "townsperson", "townsperson")
    player(game, "townsperson").eliminate!(how: "gm_override")
    assert_equal "mafia", GameOutcome.winning_team(game), "the silencer counts toward parity"
  end

  # --- Mayor ---

  def decree_ballots(game, mayor_target:, others_target:)
    mayor = player(game, "mayor")
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, others_target ] }
    ballots[mayor.id.to_s] = mayor_target
    ballots["mayor_decree"] = "1"
    ballots
  end

  test "mayoral decree eliminates the mayor's target over a majority against someone else" do
    game = build_game("mafia", "mayor", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    majority_target = player(game, "townsperson")
    decree_target = player(game, "mafia")

    VoteResolver.new(game).resolve!(
      decree_ballots(game, mayor_target: decree_target.id.to_s, others_target: majority_target.id.to_s)
    )

    assert_not decree_target.reload.alive?
    assert_equal "day_vote", decree_target.eliminated_how
    assert majority_target.reload.alive?
    death = game.game_events.public_events.find_by(event_type: "player_died")
    assert_includes death.description, decree_target.name
    assert_match(/decree/i, death.description)
    assert game.votes.exists?(voter_player: player(game, "mayor"), mayor_decree: true)
  end

  test "mayoral decree eliminates even when the votes are tied" do
    game = build_game("mafia", "mayor", "townsperson", "townsperson")
    game.update!(status: :voting)
    a, b = player(game, "townsperson"), player(game, "townsperson", 1)
    victim = player(game, "mafia")
    ballots = {
      player(game, "mayor").id.to_s => victim.id.to_s,
      victim.id.to_s => a.id.to_s,
      a.id.to_s => b.id.to_s,
      b.id.to_s => a.id.to_s,
      "mayor_decree" => "1"
    }

    VoteResolver.new(game).resolve!(ballots)

    assert_not victim.reload.alive?
    assert_not game.game_events.exists?(event_type: "no_elimination")
  end

  test "decree announcement reveals the role when the game reveals roles on death" do
    game = build_game("mafia", "mayor", "townsperson", "townsperson", role_reveal: :on_death)
    game.update!(status: :voting)
    victim = player(game, "mafia")

    VoteResolver.new(game).resolve!(decree_ballots(game, mayor_target: victim.id.to_s, others_target: "abstain"))

    death = game.game_events.public_events.find_by(event_type: "player_died")
    assert_match(/Mafia/, death.description)
  end

  test "the decree only works once per game" do
    game = build_game("mafia", "mayor", "townsperson", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    first_victim = player(game, "townsperson")
    VoteResolver.new(game).resolve!(decree_ballots(game, mayor_target: first_victim.id.to_s, others_target: "abstain"))
    assert_not first_victim.reload.alive?
    assert_not Roles::Mayor.decree_available?(game), "form should stop offering the checkbox"

    game.update!(status: :voting) # skip night 2 straight to voting
    second_target = player(game, "townsperson", 1)
    majority_target = player(game, "townsperson", 2)
    VoteResolver.new(game).resolve!(
      decree_ballots(game, mayor_target: second_target.id.to_s, others_target: majority_target.id.to_s)
    )

    assert second_target.reload.alive?, "a spent decree is just a normal vote"
    assert_not majority_target.reload.alive?, "the normal tally decides"
    assert_not game.votes.where(day_number: 2).exists?(mayor_decree: true)
  end

  test "a decree with an abstain ballot falls through to the tally and keeps the power" do
    game = build_game("mafia", "mayor", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    majority_target = player(game, "mafia")

    VoteResolver.new(game).resolve!(
      decree_ballots(game, mayor_target: "abstain", others_target: majority_target.id.to_s)
    )

    assert_not majority_target.reload.alive?, "the normal tally still runs"
    assert_not game.votes.exists?(mayor_decree: true)
    assert Roles::Mayor.decree_available?(game.reload)
  end

  test "a dead mayor cannot decree" do
    game = build_game("mafia", "mayor", "townsperson", "townsperson", "townsperson")
    player(game, "mayor").eliminate!(how: "gm_override")
    game.update!(status: :voting)
    assert_not Roles::Mayor.decree_available?(game)
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, "abstain" ] }
    ballots["mayor_decree"] = "1"

    VoteResolver.new(game).resolve!(ballots)

    assert_not game.votes.exists?(mayor_decree: true)
    assert_equal 4, game.players.alive.count, "all abstained, so no one dies"
    assert game.game_events.exists?(event_type: "no_elimination")
  end

  test "reopening the voting phase restores the decree" do
    game = build_game("mafia", "mayor", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    victim = player(game, "townsperson")
    VoteResolver.new(game).resolve!(decree_ballots(game, mayor_target: victim.id.to_s, others_target: "abstain"))
    assert game.reload.night?
    assert_not Roles::Mayor.decree_available?(game)

    result = PhaseReopener.new(game).reopen!

    assert result.ok
    assert victim.reload.alive?
    assert game.reload.voting?
    assert Roles::Mayor.decree_available?(game), "the kept same-day vote rows don't count as spent"
    assert game.votes.exists?(day_number: game.day_number, mayor_decree: true),
      "the decree ballot survives to pre-check the form's checkbox"
  end

  test "games without a mayor ignore a stray decree flag" do
    game = build_game("mafia", "townsperson", "townsperson")
    game.update!(status: :voting)
    assert_not Roles::Mayor.decree_available?(game)
    victim = player(game, "townsperson")
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, victim.id.to_s ] }
    ballots[victim.id.to_s] = "abstain"
    ballots["mayor_decree"] = "1"

    VoteResolver.new(game).resolve!(ballots)

    assert_not victim.reload.alive?, "the normal tally decides"
    assert_not game.votes.exists?(mayor_decree: true)
    death = game.game_events.public_events.find_by(event_type: "player_died")
    assert_no_match(/decree/i, death.description)
  end

  # --- Vote resolution ---

  test "majority vote eliminates and advances to next night" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    victim = player(game, "townsperson")
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, victim.id.to_s ] }
    ballots[victim.id.to_s] = "abstain"

    VoteResolver.new(game).resolve!(ballots)

    assert_not victim.reload.alive?
    assert_equal "day_vote", victim.eliminated_how
    assert game.reload.night?
    assert_equal 2, game.day_number
  end

  test "tie vote eliminates no one" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson")
    game.update!(status: :voting)
    a, b = player(game, "townsperson"), player(game, "doctor")
    ballots = {
      player(game, "mafia").id.to_s => a.id.to_s,
      a.id.to_s => b.id.to_s,
      b.id.to_s => a.id.to_s,
      player(game, "townsperson", 1).id.to_s => b.id.to_s
    }

    VoteResolver.new(game).resolve!(ballots)

    assert_equal 4, game.players.alive.count
    assert game.game_events.exists?(event_type: "no_elimination")
    assert game.reload.night?
  end

  test "all abstain eliminates no one" do
    game = build_game("mafia", "townsperson", "townsperson")
    game.update!(status: :voting)
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, "abstain" ] }

    VoteResolver.new(game).resolve!(ballots)

    assert_equal 3, game.players.alive.count
    assert game.game_events.exists?(event_type: "no_elimination")
  end

  test "voting out the last mafia wins for town" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson")
    game.update!(status: :voting)
    mafia = player(game, "mafia")
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, mafia.id.to_s ] }
    ballots[mafia.id.to_s] = "abstain"

    VoteResolver.new(game).resolve!(ballots)

    assert game.reload.completed?
    assert_equal "town", game.winning_team
  end

  test "jester voted out wins and ends the game" do
    game = build_game("mafia", "mafia", "jester", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    jester = player(game, "jester")
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, jester.id.to_s ] }
    ballots[jester.id.to_s] = "abstain"

    VoteResolver.new(game).resolve!(ballots)

    assert game.reload.completed?
    assert_equal "jester", game.winning_team
    assert_equal 1, game.day_number
  end

  test "jester win takes precedence over mafia parity from the same vote" do
    game = build_game("mafia", "jester", "townsperson")
    game.update!(status: :voting)
    jester = player(game, "jester")
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, jester.id.to_s ] }
    ballots[jester.id.to_s] = "abstain"

    VoteResolver.new(game).resolve!(ballots)

    assert game.reload.completed?
    assert_equal "jester", game.winning_team
  end

  test "jester killed at night just loses" do
    game = build_game("mafia", "jester", "townsperson", "townsperson", "townsperson")
    jester = player(game, "jester")

    resolve_night!(game, "mafia" => jester.id.to_s)
    GameOutcome.check!(game)

    assert_not game.reload.completed?
    assert_nil game.winning_team
  end

  # --- Win conditions directly ---

  test "mafia parity counts all non-mafia including neutrals" do
    game = build_game("mafia", "jester", "townsperson")
    assert_nil GameOutcome.winning_team(game)

    player(game, "townsperson").eliminate!(how: "gm_override")
    assert_equal "mafia", GameOutcome.winning_team(game)
  end

  test "town wins when no mafia remain" do
    game = build_game("mafia", "townsperson", "townsperson")
    player(game, "mafia").eliminate!(how: "gm_override")
    assert_equal "town", GameOutcome.winning_team(game)
  end

  # --- Phase reopen ---

  test "reopening a resolved night revives the victim and keeps its actions for editing" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")
    doctor_target = player(game, "townsperson", 1)
    resolve_night!(game, "mafia" => victim.id.to_s, "doctor" => doctor_target.id.to_s)
    assert game.reload.dawn?

    result = PhaseReopener.new(game).reopen!

    assert result.ok
    assert victim.reload.alive?
    assert game.reload.night?
    assert_not game.game_events.exists?(event_type: "player_died")
    kill = game.night_actions.find_by(action_type: "kill")
    protect = game.night_actions.find_by(action_type: "protect")
    assert_equal victim, kill.target_player, "the mafia target survives the reopen to pre-fill the form"
    assert_equal doctor_target, protect.target_player, "the doctor target survives the reopen to pre-fill the form"
  end

  test "resubmitting a reopened night resolves the tweaked entry without duplicates" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")
    corrected = player(game, "townsperson", 1)
    resolve_night!(game, "mafia" => victim.id.to_s, "doctor" => "")
    PhaseReopener.new(game).reopen!

    resolve_night!(game, "mafia" => corrected.id.to_s, "doctor" => "")

    assert victim.reload.alive?
    assert_not corrected.reload.alive?
    assert game.reload.dawn?
    assert_equal 2, game.night_actions.where(day_number: 1).count,
      "one kill and one protect — the kept entries were replaced, not duplicated"
    assert_equal 1, game.game_events.where(event_type: "night_actions").count
    assert_equal 1, game.game_events.where(event_type: "player_died").count
  end

  test "reopening from night returns to the previous day's voting" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    victim = player(game, "townsperson")
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, victim.id.to_s ] }
    ballots[victim.id.to_s] = "abstain"
    VoteResolver.new(game).resolve!(ballots)
    assert game.reload.night?
    assert_equal 2, game.day_number

    result = PhaseReopener.new(game).reopen!

    assert result.ok
    assert victim.reload.alive?
    assert game.reload.voting?
    assert_equal 1, game.day_number
    assert_equal 5, game.votes.count, "the reopened vote keeps its ballots for the pre-filled form"
    assert_equal victim, game.votes.find_by(voter_player: player(game, "mafia")).target_player
  end

  test "resubmitting a reopened vote resolves the tweaked ballots without duplicates" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    victim = player(game, "townsperson")
    corrected = player(game, "townsperson", 1)
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, victim.id.to_s ] }
    ballots[victim.id.to_s] = "abstain"
    VoteResolver.new(game).resolve!(ballots)
    PhaseReopener.new(game).reopen!

    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, corrected.id.to_s ] }
    ballots[corrected.id.to_s] = "abstain"
    VoteResolver.new(game).resolve!(ballots)

    assert victim.reload.alive?
    assert_not corrected.reload.alive?
    assert game.reload.night?
    assert_equal 2, game.day_number
    assert_equal 5, game.votes.where(day_number: 1).count,
      "the kept ballots were replaced, not duplicated"
    assert_equal 1, game.game_events.where(event_type: "player_died").count
  end

  test "voting phase reopens back to day" do
    game = build_game("mafia", "townsperson", "townsperson")
    game.update!(status: :voting)

    result = PhaseReopener.new(game).reopen!

    assert result.ok
    assert game.reload.day?
  end

  test "night 1 cannot reopen a nonexistent earlier phase" do
    game = build_game("mafia", "townsperson", "townsperson")

    result = PhaseReopener.new(game).reopen!

    assert_not result.ok
  end

  test "reopening a completed game unwinds the ending phase" do
    game = build_game("mafia", "mafia", "townsperson", "townsperson", "townsperson")
    victim = player(game, "townsperson")
    resolve_night!(game, "mafia" => victim.id.to_s)
    GameOutcome.check!(game)
    assert game.reload.completed?

    result = PhaseReopener.new(game).reopen!

    assert result.ok
    assert victim.reload.alive?
    assert game.reload.night?
    assert_nil game.winning_team
    assert_not game.game_events.exists?(event_type: "game_ended")
  end

  test "reopening a vote-completed game returns to voting" do
    game = build_game("mafia", "doctor", "townsperson", "townsperson")
    game.update!(status: :voting)
    mafia = player(game, "mafia")
    ballots = game.players.alive.to_h { |voter| [ voter.id.to_s, mafia.id.to_s ] }
    ballots[mafia.id.to_s] = "abstain"
    VoteResolver.new(game).resolve!(ballots)
    assert game.reload.completed?

    result = PhaseReopener.new(game).reopen!

    assert result.ok
    assert mafia.reload.alive?
    assert game.reload.voting?
    assert_equal 4, game.votes.where(day_number: game.day_number).count,
      "the reopened vote keeps its ballots for the pre-filled form"
    assert_nil game.winning_team
  end

  # --- GM overrides ---

  test "GM silence overrides patch role-derived effects in both directions" do
    game = build_game("mafia", "boxer", "townsperson", "townsperson", "townsperson")
    punched = player(game, "townsperson")
    bystander = player(game, "townsperson", 1)

    resolve_night!(game, "mafia" => "", "boxer" => punched.id.to_s)
    game.update!(status: :day)
    assert_equal [ :silenced ], punched.status_effects

    punched.update!(silence_override: "unsilenced")
    bystander.update!(silence_override: "silenced")

    assert_equal [], punched.status_effects, "the override masks the punch"
    assert_equal [ :silenced ], bystander.status_effects
  end

  test "GM silence overrides wear off when the next night begins" do
    game = build_game("mafia", "townsperson", "townsperson", "townsperson")
    silenced = player(game, "townsperson")
    silenced.update!(silence_override: "silenced")
    game.update!(status: :voting)

    VoteResolver.new(game).resolve!(game.players.alive.to_h { |voter| [ voter.id.to_s, "abstain" ] })

    assert game.reload.night?
    assert_nil silenced.reload.silence_override
  end

  test "a GM ability restore refunds the vigilante's bullet" do
    game = build_game("mafia", "vigilante", "townsperson", "townsperson", "townsperson", "townsperson")
    first_victim = player(game, "townsperson")
    second_victim = player(game, "townsperson", 1)

    resolve_night!(game, "mafia" => "", "vigilante" => first_victim.id.to_s)
    game.update!(status: :night, day_number: 2)
    assert_not Roles::Vigilante.one_use_available?(game)

    player(game, "vigilante").increment!(:ability_restores)
    assert_includes game.active_night_roles, Roles::Vigilante, "the restored vigilante is prompted again"

    resolve_night!(game, "mafia" => "", "vigilante" => second_victim.id.to_s)
    assert_not second_victim.reload.alive?

    game.update!(status: :night, day_number: 3)
    assert_not Roles::Vigilante.one_use_available?(game), "the refunded bullet spends like the first"
  end

  test "a GM ability restore reloads grandma's shotgun" do
    game = build_game("mafia", "doctor", "grandma", "townsperson", "townsperson", "townsperson")
    grandma = player(game, "grandma")

    resolve_night!(game, "doctor" => grandma.id.to_s, "mafia" => "")
    game.update!(status: :night, day_number: 2)
    assert_not Roles::Grandma.one_use_available?(game, grandma.reload)

    grandma.increment!(:ability_restores)
    resolve_night!(game, "mafia" => grandma.id.to_s)

    assert_not player(game, "mafia").reload.alive?, "the reloaded shotgun fires again"
    assert grandma.reload.alive?
  end

  test "a GM ability restore hands back the mayoral decree" do
    game = build_game("mafia", "mayor", "townsperson", "townsperson", "townsperson", "townsperson")
    game.update!(status: :voting)
    first_victim = player(game, "townsperson")
    VoteResolver.new(game).resolve!(decree_ballots(game, mayor_target: first_victim.id.to_s, others_target: "abstain"))
    assert_not Roles::Mayor.decree_available?(game)

    player(game, "mayor").increment!(:ability_restores)
    assert Roles::Mayor.decree_available?(game)

    game.update!(status: :voting) # skip night 2 straight to voting
    second_victim = player(game, "townsperson", 1)
    VoteResolver.new(game).resolve!(decree_ballots(game, mayor_target: second_victim.id.to_s, others_target: "abstain"))

    assert_not second_victim.reload.alive?, "the restored decree works again"
    assert_not Roles::Mayor.decree_available?(game.reload), "and is spent again after use"
  end
end
