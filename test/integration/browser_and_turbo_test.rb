require "test_helper"

# Things that only go wrong in a real browser: Turbo's page cache and head
# merging, the referrer policy, and which browsers are let in.
class BrowserAndTurboTest < ActionDispatch::IntegrationTest
  IOS_16 = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_7 like Mac OS X) AppleWebKit/605.1.15 " \
           "(KHTML, like Gecko) Version/16.6 Mobile/15E148 Safari/604.1".freeze
  IOS_15 = "Mozilla/5.0 (iPhone; CPU iPhone OS 15_8 like Mac OS X) AppleWebKit/605.1.15 " \
           "(KHTML, like Gecko) Version/15.6 Mobile/15E148 Safari/604.1".freeze

  setup do
    @gm = users(:gm)
  end

  test "an iPhone stuck on iOS 16 is let in; one on iOS 15 is told to update" do
    get new_user_session_path, headers: { "User-Agent" => IOS_16 }
    assert_response :success

    get new_user_session_path, headers: { "User-Agent" => IOS_15 }
    assert_response :not_acceptable
  end

  test "the theme's style tag is one Turbo swaps, not one it piles up" do
    sign_in @gm
    get root_path
    assert_select "head style#theme-tokens[data-turbo-track=dynamic]", 1
  end

  test "flash toasts stay out of Turbo's page cache" do
    sign_in @gm
    post games_path, params: { game: { name: "Kite night", flavor: "werewolf", role_reveal: "never" } }
    follow_redirect!
    assert_select ".toast[data-turbo-temporary]", text: /Kite night is ready/
  end

  test "signed-in pages say so, so signing out can empty Turbo's cache" do
    sign_in @gm
    get root_path
    assert_select "body[data-signed-in]"

    delete destroy_user_session_path
    follow_redirect!
    follow_redirect! if response.redirect?
    assert_select "body:not([data-signed-in])"
  end

  test "the account menu closes on a press outside it and before Turbo caches the page" do
    sign_in @gm
    get root_path
    assert_select "details.user-menu[data-action~='pointerdown@document->menu#outside'][data-action~='turbo:before-cache@document->menu#reset']"
  end
end
