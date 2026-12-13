require "test_helper"

# THE ONE RULE: the TV and players' phones never show anything only the GM
# may know, and a phone sees only its own seat's role.
#
# This plays a whole game the way it's played: the GM on their phone, the
# TV on /watch/grace, six players who joined with the code on phones of
# their own. After every step it renders the TV and every phone, and keeps
# every live broadcast, then checks them all:
#
#   - no GM-only event (night targets, who was protected or looked at)
#     ever reaches the TV or a phone, rendered or broadcast;
#   - while the game is on, the TV names no role (reveals are off);
#   - a phone's card names only its own player, and only their role;
#   - a phone's live updates carry no content at all: only "refresh".
class OneRuleTest < ActionDispatch::IntegrationTest
  ROLES = { "mafia" => 1, "doctor" => 1, "investigator" => 1, "townsperson" => 3 }.freeze
  NAMES = %w[Ana Ben Cleo Dev Eli Fay].freeze

  setup do
    games(:weeknight).destroy
    @gm = users(:gm)
    sign_in @gm
    ActionCable.server.pubsub.clear
  end

  test "the TV and the phones see only what they may, from setup to the end" do
    post games_path, params: { game: { name: "Friday", flavor: "werewolf", role_reveal: "never" } }
    game = @gm.games.order(:id).last

    # Everyone joins on their own phone, with the code.
    phones = NAMES.to_h do |name|
      phone = open_session
      phone.get play_path(game.join_code.downcase)
      phone.post play_join_path(game.join_code), params: { player: { name: name } }
      assert_equal 302, phone.response.status, phone.response.body
      [ name, phone ]
    end
    check_everything(game, phones)

    post game_role_assignment_path(game), params: { counts: ROLES }
    players = game.players.reload.index_by(&:name)
    assert players.values.all?(&:role_key)
    check_everything(game, phones)

    post game_start_path(game)
    assert game.reload.night?
    check_everything(game, phones)

    by_role = players.values.group_by(&:role_key)
    wolf, healer, seer = by_role["mafia"].first, by_role["doctor"].first, by_role["investigator"].first
    victim, saved = by_role["townsperson"].first(2)

    # Night 1: the wolf goes after a villager, the healer protects another,
    # the seer looks at the wolf. Secrets only the GM may know.
    post game_night_resolution_path(game), params: { targets: {
      mafia: victim.id, doctor: { healer.id => saved.id }, investigator: seer.id == wolf.id ? "" : wolf.id
    } }
    assert game.reload.dawn?
    assert game.game_events.where(public: false).exists?, "the night left GM-only notes to keep secret"
    check_everything(game, phones)

    post game_phase_advance_path(game) # day
    check_everything(game, phones)
    post game_phase_advance_path(game) # voting
    check_everything(game, phones)

    # Everyone still in votes the wolf out (the wolf skips), and the village wins.
    ballots = game.players.alive.to_h { |p| [ p.id.to_s, p == wolf ? "" : wolf.id.to_s ] }
    post game_vote_resolution_path(game), params: { ballots: ballots }
    assert game.reload.completed?
    assert_equal "town", game.winning_team
    check_everything(game, phones)

    check_broadcasts(game)
  end

  test "a reveal setting shows only the roles it says, and only once they're out" do
    game = @gm.games.create!(name: "Reveal", flavor: "mafia", role_reveal: "on_vote", status: :voting, day_number: 2)
    wolf = game.players.create!(name: "Wes", role_key: "mafia", alive: false, eliminated_how: "night_kill", eliminated_on_day: 1)
    voted = game.players.create!(name: "Vic", role_key: "doctor")
    game.players.create!(name: "Ivy", role_key: "investigator")
    game.players.create!(name: "Tom", role_key: "townsperson")
    game.players.create!(name: "Tia", role_key: "mafia")

    get tv_path("grace")
    assert_no_match(/Mafia|Doctor|Investigator|Townsperson/, css_select("#tv").text)

    ballots = game.players.alive.to_h { |p| [ p.id.to_s, voted.id.to_s ] }
    post game_vote_resolution_path(game), params: { ballots: ballots }
    assert_not voted.reload.alive?

    get tv_path("grace")
    tv = css_select("#tv").text
    assert_match(/Doctor/, tv, "voted out, and the setting reveals votes")
    assert_no_match(/Mafia|Investigator|Townsperson/, tv, "killed at night (#{wolf.name}) stays secret, the living too")
  end

  private

  # Every render the table can see, after this step.
  def check_everything(game, phones)
    game.reload
    secrets = gm_only_texts(game)

    get tv_path("grace")
    assert_response :success
    tv = css_select("#tv").text
    assert_no_secrets(tv, secrets, "TV during #{game.status}")
    unless game.completed?
      role_names(game).each { |name| assert_no_match(/\b#{name}\b/, tv, "the TV named a role during #{game.status}") }
    end

    phones.each do |name, phone|
      phone.get play_path(game.join_code)
      assert_equal 200, phone.response.status
      card = Nokogiri::HTML(phone.response.body).at_css("#player_card")
      assert card, "#{name}'s phone shows their card"
      text = card.text
      assert_no_secrets(text, secrets, "#{name}'s phone during #{game.status}")
      (NAMES - [ name ]).each { |other| assert_no_match(/\b#{other}\b/, text, "#{name}'s phone named #{other}") }

      me = game.players.find_by!(name: name)
      shown = card.css(".role-card-name").map { |node| node.text.strip }
      # Nothing until night 1 (the GM can still re-deal or swap), then
      # only their own role.
      expected = game.setup? ? [] : [ me.role_name ].compact
      assert_equal expected, shown, "#{name}'s phone shows their own role (once the game starts), and no other"
      assert_no_match(/\b#{me.role_name}\b/, text, "#{name}'s phone named their role during setup") if game.setup? && me.role_name
    end
  end

  # Every live update, all game long.
  def check_broadcasts(game)
    adapter = ActionCable.server.pubsub
    streams = adapter.send(:channels_data) # the test adapter keeps every broadcast by stream
    assert streams.any?, "the game broadcast something"
    secrets = gm_only_texts(game)
    tv_stream = stream_name([ @gm, :tv ])

    game.players.each do |player|
      card_stream = stream_name([ player, :card, player.claim_digest ])
      messages = adapter.broadcasts(card_stream)
      assert messages.any?, "#{player.name}'s phone heard about the deal and the end"
      messages.each do |message|
        html = JSON.parse(message)
        assert_equal %(<turbo-stream action="refresh"></turbo-stream>), html.gsub(/ request-id="[^"]*"/, ""),
          "a phone's stream carries only refreshes"
      end
    end

    adapter.broadcasts(tv_stream).each_with_index do |message, index|
      html = JSON.parse(message)
      assert_no_secrets(html, secrets, "TV broadcast #{index}")
    end

    streams.each_key do |stream|
      next if stream == tv_stream

      adapter.broadcasts(stream).each do |message|
        assert_match(/\A<turbo-stream action="refresh"/, JSON.parse(message), "only the TV's stream carries content")
      end
    end
  end

  # Turbo's name for a stream (what turbo_stream_from signs), without its
  # channel prefix: the test adapter keeps broadcasts under this.
  def stream_name(streamables) = Turbo::StreamsChannel.send(:stream_name_from, streamables)

  def gm_only_texts(game)
    game.game_events.where(public: false).pluck(:description)
  end

  def role_names(game)
    Roles::REGISTRY.values.map { |role| role.display_name(game) }
  end

  def assert_no_secrets(text, secrets, where)
    secrets.each { |secret| assert_not_includes text, secret, "#{where} showed a GM-only note" }
  end
end
