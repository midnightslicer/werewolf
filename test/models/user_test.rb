require "test_helper"

class UserTest < ActiveSupport::TestCase
  test "a password is required unless signing up with a passkey" do
    user = User.new(first_name: "Kid", email: "kid@example.com")
    assert_not user.valid?
    assert user.errors.include?(:password)

    user.signing_up_with_passkey = true
    assert user.valid?
  end

  test "two-factor setup needs a correct code and returns recovery codes" do
    user = users(:gm)
    secret = HearthAuth::Totp.random_secret
    assert_nil user.enable_two_factor!(secret, "000000") unless HearthAuth::Totp.code_at(secret, HearthAuth::Totp.time_step) == "000000"

    codes = user.enable_two_factor!(secret, HearthAuth::Totp.code_at(secret, HearthAuth::Totp.time_step))
    assert_equal HearthAuth.config.recovery_code_count, codes.size
    assert user.two_factor_enabled?
    assert_not_includes user.reload.otp_recovery_codes, codes.first, "only digests are stored"
    assert_not_equal secret, user.read_attribute_before_type_cast(:otp_secret), "the secret is encrypted at rest"
  end

  test "suggested colors avoid ones already taken" do
    taken = User.pluck(:color)
    20.times { assert_not_includes taken, User.suggested_color }
  end

  test "a username is suggested from the first name, and kept unique" do
    first = User.create!(first_name: "Grace Ann", email: "ga@example.com", password: "password123")
    assert_equal "grace-ann", first.username
    second = User.create!(first_name: "Grace", email: "g2@example.com", password: "password123")
    assert_equal "grace-2", second.username, "grace is taken by the fixture"
  end

  test "a username is short lowercase letters, numbers and dashes, and not a page's name" do
    user = users(:gm)
    [ "Has Space", "-dash", "x", "play", "admin" ].each do |name|
      user.username = name
      assert_not user.valid?, "#{name.inspect} should be refused"
    end
    user.username = " Grace-M2 "
    assert user.valid?
    assert_equal "grace-m2", user.username, "lowercased, so it's easy to type on a TV"
  end

  test "resetting sign-in security clears passkeys and 2FA" do
    user = users(:gm)
    secret = HearthAuth::Totp.random_secret
    user.enable_two_factor!(secret, HearthAuth::Totp.code_at(secret, HearthAuth::Totp.time_step))
    user.passkeys.create!(external_id: "abc", public_key: "x", algorithm: -7, name: "Phone")

    user.reset_sign_in_security!
    assert_not user.reload.two_factor_enabled?
    assert_empty user.passkeys
  end

  test "a new account has already seen this version's news, so the pop-up waits for the next update" do
    user = User.create!(email: "new@example.test", password: "a-long-test-password", first_name: "Nia")
    assert_equal AppVersion::CURRENT, user.last_seen_version
  end
end
