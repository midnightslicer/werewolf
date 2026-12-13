# First-run setup: Hearth Auth makes the first (admin) account behind the
# setup code (HearthAuth::SetupController). Here: its color and username,
# and restoring a backup zip from another server instead.
class SetupController < HearthAuth::SetupController
  rate_limit to: 5, within: 5.minutes, only: :restore, name: "setup-restore", with: -> {
    redirect_to setup_path, alert: "Too many restores. Wait a few minutes and try again."
  }

  # POST /setup/restore: a backup zip from Admin > Backup on another server.
  # Replaces this (empty) server's data; everyone then signs in as before.
  def restore
    file = params[:backup]
    unless file.respond_to?(:path)
      redirect_to setup_path, alert: "Choose a backup zip to restore."
      return
    end

    result = Backup.restore(file.path)
    session.delete(:setup_unlocked)
    # Emailed links should point here now, as on a fresh setup.
    Setting.set("app_url", request.base_url) unless ENV["APP_URL"].present?
    redirect_to new_user_session_path, notice: result.summary
  rescue Backup::Invalid => error
    redirect_to setup_path, alert: error.message
  end

  private

  def new_signup_user(attributes = {})
    User.new({ color: User.suggested_color }.merge(attributes))
  end

  # Links in emails need the public address; this is the one the admin is
  # using right now. Editable in Admin > Settings; APP_URL overrides.
  def after_first_account(_user)
    Setting.set("app_url", request.base_url) if Setting.get("app_url").blank?
  end

  def after_setup_path = games_path
end
