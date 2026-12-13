require "test_helper"

class GameTest < ActiveSupport::TestCase
  setup do
    @account = User.create!(email: "game-gm@example.com", password: "password123", first_name: "Gail")
  end

  test "active? covers every in-progress status and nothing else" do
    game = @account.games.create!(name: "Table")

    assert_not game.active?, "setup games are not active"

    %i[night dawn day voting].each do |status|
      game.status = status
      assert game.active?, "#{status} games are active"
    end

    game.status = :completed
    assert_not game.active?, "completed games are not active"
  end

  test "a second game cannot start while one is in progress" do
    @account.games.create!(name: "Running", status: :night, day_number: 1)
    draft = @account.games.create!(name: "Draft")

    draft.status = :night
    assert_not draft.valid?
    assert_equal [ I18n.t("activerecord.errors.models.game.another_active_game") ],
      draft.errors.full_messages
  end

  test "a game can start once the other one completes" do
    finished = @account.games.create!(name: "Done", status: :night, day_number: 1)
    finished.update!(status: :completed)

    draft = @account.games.create!(name: "Next")
    assert draft.update(status: :night, day_number: 1)
  end

  test "phase changes within one active game stay valid" do
    game = @account.games.create!(name: "Running", status: :night, day_number: 1)

    assert game.update(status: :day)
    assert game.update(status: :voting)
  end

  test "another GM's active game does not block this one" do
    other = User.create!(email: "other-gm@example.com", password: "password123", first_name: "Otto")
    other.games.create!(name: "Elsewhere", status: :night, day_number: 1)

    game = @account.games.create!(name: "Here")
    assert game.update(status: :night, day_number: 1)
  end
end
