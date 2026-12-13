# A single-use, expiring link to make an account here (HearthAuth::Invitable:
# token digest, expiry, accept!). Only a digest of the link's token is
# stored. There are no groups: everyone runs games of their own.
class Invitation < ApplicationRecord
  include HearthAuth::Invitable

  validate :email_not_taken, on: :create

  # Hearth Auth asks every invitation for its group (the mailer and the
  # join page name it); here there's none, so they name the app instead.
  def group = nil

  private

  def email_not_taken
    errors.add(:email, "already has an account here") if existing_user
  end
end
