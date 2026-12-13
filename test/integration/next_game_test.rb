require "test_helper"

# Moving on to the next game: the same people, and their phones follow.
class NextGameTest < ActionDispatch::IntegrationTest
  setup do
    @gm = users(:gm)
    @game = @gm.games.create!(name: "First", flavor: "werewolf")
    @ana = @game.players.create!(name: "Ana", role_key: "mafia")
    @ben = @game.players.create!(name: "Ben", role_key: "doctor")
    @cat = @game.players.create!(name: "Cat", role_key: "townsperson")
    # Ana's phone takes her seat.
    post play_seat_path(@game.join_code), params: { player_id: @ana.id }
    @game.update!(status: :completed, winning_team: "town")
    @phone = cookies.to_hash.slice("device")
  end

  test "after a rematch, Ana's phone on the old game goes to her seat in the new one" do
    sign_in_as_gm
    post game_rematch_path(@game)
    rematch = @gm.games.order(:id).last

    as_phone { get play_path(@game.join_code) }
    assert_redirected_to play_path(rematch.join_code)
    assert rematch.players.find_by!(name: "Ana").claimed?
  end

  test "a new game can bring the last game's people, and their phones follow" do
    sign_in_as_gm
    get new_game_path
    assert_select "input[name=bring_players_from][value='#{@game.id}'][checked]"

    post games_path, params: { game: { name: "Second", flavor: "mafia", role_reveal: "never" }, bring_players_from: @game.id }
    second = @gm.games.find_by!(name: "Second")
    assert_equal %w[Ana Ben Cat], second.players.order(:seat_number).map(&:name)
    assert second.players.find_by!(name: "Ana").claimed?
    assert_nil second.players.find_by!(name: "Ana").role_key, "roles are dealt fresh"

    as_phone { get play_path(@game.join_code) }
    assert_redirected_to play_path(second.join_code)
  end

  test "unticked, the new game starts with an empty table" do
    sign_in_as_gm
    post games_path, params: { game: { name: "Fresh", flavor: "werewolf", role_reveal: "never" } }
    assert_empty @gm.games.find_by!(name: "Fresh").players
  end

  test "another GM's game can't be copied" do
    sign_in users(:outsider)
    post games_path, params: { game: { name: "Theirs", flavor: "werewolf", role_reveal: "never" }, bring_players_from: @game.id }
    assert_empty users(:outsider).games.find_by!(name: "Theirs").players
  end

  test "the GM sees the join code all game long" do
    sign_in_as_gm
    @game.update!(status: :night, day_number: 2)
    get game_path(@game)
    assert_select ".join-code-chip .join-code", @game.join_code
  end

  private

  def sign_in_as_gm
    sign_in @gm
  end

  # Requests made with Ana's phone's cookie, in this session.
  test "a new game takes the TV from the last game's result, with its join code" do
    sign_in_as_gm
    get "/watch/#{@gm.username}"
    assert_select ".tv-phase-completed"

    post games_path, params: { game: { name: "Second", flavor: "werewolf", role_reveal: "never" } }
    second = @gm.games.find_by!(name: "Second")
    get "/watch/#{@gm.username}"
    assert_select ".tv-phase-completed", count: 0
    assert_select ".tv-code", text: second.join_code
  end

  test "opening a game being set up puts it back on the TV" do
    sign_in_as_gm
    later = @gm.games.create!(name: "Later", flavor: "werewolf")
    older = @gm.games.create!(name: "Older", flavor: "werewolf", updated_at: 1.hour.ago)
    assert_equal later, @gm.tv_game

    get game_path(older)
    assert_equal older, @gm.reload.tv_game
  end

  test "opening a game being set up leaves a game in play on the TV" do
    sign_in_as_gm
    playing = @gm.games.create!(name: "Playing", flavor: "werewolf")
    playing.update!(status: :night, day_number: 1)
    waiting = @gm.games.create!(name: "Waiting", flavor: "werewolf", updated_at: 1.hour.ago)

    get game_path(waiting)
    assert_equal playing, @gm.reload.tv_game
  end

  test "a phone left out of the new game goes to its join page, and a seat there waits for night 1" do
    sign_in_as_gm
    post games_path, params: { game: { name: "Second", flavor: "werewolf", role_reveal: "never" } }
    second = @gm.games.find_by!(name: "Second")

    as_phone { get play_path(@game.join_code) }
    assert_redirected_to play_path(second.join_code)

    as_phone { post play_join_path(second.join_code), params: { player: { name: "Ana" } } }
    as_phone { get play_path(second.join_code) }
    assert_response :success
    assert_includes response.body, I18n.t("plays.card.waiting")
  end

  test "a phone on a game still in play stays put while the GM opens another game's setup" do
    @game.update!(status: :day, winning_team: nil)
    sign_in_as_gm
    waiting = @gm.games.create!(name: "Waiting", flavor: "werewolf", updated_at: 1.hour.ago)
    get game_path(waiting)

    as_phone { get play_path(@game.join_code) }
    assert_response :success
  end

  def as_phone
    cookies["device"] = @phone["device"]
    yield
  end
end
