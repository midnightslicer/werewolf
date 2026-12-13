require "test_helper"

class TvTest < ActionDispatch::IntegrationTest
  setup do
    # The TV shows the GM's most recent game; keep the setup game out of the way.
    games(:weeknight).destroy
    @game = games(:dinner_party)
  end

  test "a finished game says who won in its headline, and not a second time underneath" do
    # What GameOutcome.check! logs when a game ends.
    ended = @game.t("events.game_over", team: @game.t("winners.town"))
    @game.log_event!(event_type: "game_ended", description: ended, public: true, phase: "voting")
    @game.touch

    get "/watch/grace"
    assert_response :success
    assert_select ".tv-phase-completed", count: 1
    assert_no_match ended, response.body
  end

  test "dawn still shows the moon until the GM starts the day" do
    @game.update!(status: "dawn", winning_team: nil, updated_at: Time.current)
    get "/watch/grace"
    assert_response :success
    assert_select ".tv-phase-dawn", count: 1
    moon = ApplicationController.helpers.icon(:moon)
    assert_includes css_select(".tv-phase-dawn").first.to_html, Nokogiri::HTML5.fragment(moon).to_html.strip[0, 40]
  end
end
