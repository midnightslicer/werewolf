# Invitation links: Hearth Auth handles the join form and its passkey or
# password (HearthAuth::InvitationsController). There's no group to join,
# so someone already signed in has nothing to accept: they're asked to
# pass the link on, or sign out if it's for another email of theirs.
class InvitationsController < HearthAuth::InvitationsController
  private

  def find_invitation(raw_token)
    Invitation.includes(:invited_by).find_by_raw_token(raw_token)
  end

  def new_signup_user(attributes = {})
    User.new({ color: User.suggested_color }.merge(attributes))
  end

  def accept_signed_in? = false

  def after_join_path(_user) = games_path

  def join_notice(user) = "Welcome to #{AppSettings.app_name}, #{user.display_name}!"
end
