# Saves the profile form on the account page: name, username (the TV
# screen's address), color, photo and language.
class ProfileUpdate
  PERMITTED = [ :first_name, :last_name, :username, :color, :custom_color, :avatar, :remove_avatar, :locale ].freeze

  attr_reader :user

  def initialize(user, params:)
    @user = user
    @params = params
  end

  def save
    saved = user.update(@params.require(:user).permit(*PERMITTED))
    # A new address or language: the TV (if it's open) moves with it.
    user.broadcast_tv if saved && (user.saved_change_to_username? || user.saved_change_to_locale?)
    saved
  end
end
