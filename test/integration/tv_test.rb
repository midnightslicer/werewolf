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
    assert_select ".tv-kicker", text: /It lasted #{@game.day_number} night/
  end

  test "dawn still shows the moon until the GM starts the day" do
    @game.update!(status: "dawn", winning_team: nil, updated_at: Time.current)
    get "/watch/grace"
    assert_response :success
    assert_select ".tv-phase-dawn", count: 1
    moon = ApplicationController.helpers.icon(:moon)
    assert_includes css_select(".tv-phase-dawn").first.to_html, Nokogiri::HTML5.fragment(moon).to_html.strip[0, 40]
  end

  test "the TV shows only the latest step's news, not the whole game's history" do
    # Night 3: the fixtures already hold night 2's death and day 3's vote.
    @game.update!(status: "night", day_number: 4, winning_team: nil, updated_at: Time.current)
    @game.log_event!(event_type: "found_dead", description: "Bob was found dead.", public: true, phase: "night")
    @game.log_event!(event_type: "found_dead", description: "Dee was found dead.", public: true, phase: "night")
    @game.log_event!(event_type: "night_actions", description: "Secret GM note.", public: false, phase: "night")
    @game.update!(status: "day")

    get "/watch/grace"
    assert_response :success
    news = css_select(".tv-news").text
    assert_match "Bob was found dead.", news
    assert_match "Dee was found dead.", news
    assert_no_match "Carol was found dead.", news, "night 2's news has gone"
    assert_no_match "Alice was voted out", news, "day 3's vote has gone"
    assert_no_match "Secret GM note", response.body
  end

  test "the join code stays on the TV while the game is going, and goes when it's over" do
    @game.update!(status: "day", winning_team: nil, updated_at: Time.current)
    get "/watch/grace"
    assert_select ".tv-footer", text: /DNNR/
    assert_select ".tv-footer", text: %r{/play}

    @game.update!(status: "completed", winning_team: "town")
    get "/watch/grace"
    assert_select ".tv-footer", count: 0
  end

  test "revealed roles wear their team's colour: the bad team's is red" do
    @game.touch
    get "/watch/grace"
    assert_response :success
    assert_select ".tv-player .team-chip.team-mafia", text: Roles::REGISTRY.fetch("mafia").display_name(@game)
    assert_select ".tv-player .team-chip.team-town", minimum: 1
  end
  test "while a game is being set up, the TV shows a QR code for its join page; not once it starts" do
    setup_game = users(:gm).games.create!(name: "Tonight", flavor: "werewolf")
    get "/watch/grace"
    assert_select ".tv-qr svg[role=img]", count: 1

    qr = RQRCode::QRCode.new("http://www.example.com/play/#{setup_game.join_code}", level: :m)
    drawn = css_select(".tv-qr svg path").first["d"]
    assert_equal qr.as_svg(use_path: true, viewbox: true, offset: 0)[/ d="([^"]+)"/, 1], drawn, "it encodes this game's join page"

    setup_game.update!(status: :night, day_number: 1)
    get "/watch/grace"
    assert_select ".tv-qr", count: 0
  end
end
