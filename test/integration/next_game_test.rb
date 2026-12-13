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
  def as_phone
    cookies["device"] = @phone["device"]
    yield
  end
end
