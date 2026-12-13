require "test_helper"

class AccountMenuTest < ActionDispatch::IntegrationTest
  test "the avatar menu holds the account and sign-out links, plus Admin for admins" do
    sign_in users(:gm)
    get root_path
    assert_select ".user-menu .user-menu-header", text: /Grace Miller.*gm@example.com/m
    assert_select ".user-menu a[href=?]", account_root_path
    assert_select ".user-menu form[action=?]", destroy_user_session_path
    assert_select "a[href=?]", admin_root_path, count: 0

    sign_out users(:gm)
    sign_in users(:admin)
    get root_path
    assert_select ".user-menu a[href=?]", admin_root_path
    assert_select ".nav-links a[href=?]", admin_root_path, count: 0
  end

  test "the main pages are in the top nav and, for phones, the tab bar, with the current one marked" do
    sign_in users(:gm)
    get new_game_path
    assert_select ".nav-links a", count: 2 # Games is the brand, Account the avatar menu
    assert_select ".tab-bar[data-controller=tab-bar] .tab-bar-link", count: 4
    assert_select ".tab-bar a[href=?]", games_path, text: "Games"
    assert_select ".tab-bar a[href=?]", tv_path("grace"), text: "TV"
    assert_select ".tab-bar a[aria-current=page]", count: 1, text: "New game"

    sign_out users(:gm)
    get new_user_session_path
    assert_select ".tab-bar", count: 0
  end
end
