# Hourly (config/recurring.yml): players' photos are gone a day after
# they're uploaded (Player::PHOTO_LIFETIME).
class PlayerPhotoSweepJob < ApplicationJob
  def perform
    Player.purge_expired_photos!
  end
end
