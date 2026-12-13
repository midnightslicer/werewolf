require "test_helper"

# Regression tests for the security review: each one pins a hole that was
# open before.
class SecurityTest < ActionDispatch::IntegrationTest
  setup do
    @admin = users(:admin)
    @member = users(:gm)
  end

  test "the saved SMTP password is never sent back to the browser" do
    Setting.set("smtp_password", "hunter2-secret")
    sign_in @admin
    get admin_settings_path
    assert_response :success
    assert_no_match(/hunter2-secret/, response.body)

    patch admin_settings_path, params: { settings: { smtp_host: "smtp.example.com", smtp_password: "" } }
    assert_equal "hunter2-secret", Setting.get("smtp_password"), "blank keeps the saved password"
    patch admin_settings_path, params: { settings: { clear_smtp_password: "1" } }
    assert_nil Setting.get("smtp_password")
  end

  test "SMTP TLS checkbox round-trips" do
    sign_in @admin
    patch admin_settings_path, params: { settings: { smtp_tls: "1" } }
    assert_equal "true", Setting.get("smtp_tls")
    patch admin_settings_path, params: { settings: { smtp_tls: "0" } }
    assert_nil Setting.get("smtp_tls")
  end

  test "invite links use the saved public address, not the Host header" do
    Setting.set("app_url", "https://werewolf.example.org")
    sign_in @admin
    post admin_invitations_path, params: { invitation: { email: "" } },
                                 headers: { "Host" => "evil.example" }
    # The redirect honors the Host header, but the link inside the page must not.
    get URI(response.location).path
    assert_select "input#invite_link[value^=?]", "https://werewolf.example.org/invitations/"
  end

  test "revoking an invitation works" do
    invitation = Invitation.create!(email: "x@example.com", invited_by: @admin)
    sign_in @admin
    delete admin_invitation_path(invitation)
    assert_redirected_to admin_invitations_path
    assert_not Invitation.exists?(invitation.id)
  end

  test "pages carry a content security policy, and ask not to be indexed" do
    sign_in @member
    get root_path
    policy = response.headers["Content-Security-Policy"]
    assert_match(/script-src 'self'/, policy)
    assert_match(/object-src 'none'/, policy)
    assert_select "meta[name=robots][content='noindex, nofollow']"
  end

  test "there is no public sign-up route" do
    get "/users/sign_up"
    assert_response :not_found
  end

  test "signed out, only sign-in, password reset, setup, invitations, the TV and joining are reachable" do
    get new_user_session_path
    assert_response :success
    get new_user_password_path
    assert_response :success
    get invitation_path("not-a-token")
    assert_response :not_found
    [ root_path, games_path, new_game_path, game_path(games(:weeknight)), account_root_path, admin_root_path ].each do |path|
      get path
      assert_redirected_to new_user_session_path, path
    end
    get "/manifest.webmanifest"
    assert_response :not_found
    get tv_path("grace")
    assert_response :success
    get new_play_path
    assert_response :success
  end

  test "photos need a signed-in person, and direct uploads are closed" do
    sign_in @member
    patch account_profile_path, params: { user: { avatar: fixture_file_upload("avatar.png", "image/png") } }
    path = Rails.application.routes.url_helpers.rails_blob_path(@member.reload.avatar, only_path: true)
    get path
    assert_response :redirect
    post rails_direct_uploads_path, params: { blob: { filename: "x.png", byte_size: 1, checksum: "x", content_type: "image/png" } }
    assert_response :forbidden

    sign_out @member
    get path
    assert_response :unauthorized
  end

  test "an admin's security reset signs the person out everywhere" do
    sign_in @member
    get root_path
    assert_response :success

    @member.reset_sign_in_security!
    get root_path
    assert_redirected_to new_user_session_path
  end

  test "a new password forgets every remembered device" do
    @member.remember_me!
    assert @member.remember_token

    @member.update!(password: "a-new-password")
    assert_nil @member.reload.remember_token
    assert_nil @member.remember_created_at
  end
end
