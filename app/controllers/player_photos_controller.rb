# Players' photos for pages without sign-in (the TV, players' phones).
# Active Storage's own links need sign-in (config/initializers/active_storage),
# so these pages link here instead: a signed id that expires, for a game
# that's still being played or just ended.
#
# The link stays the same for hours (its expiry is rounded to a 6-hour
# window), and carries the photo's blob id, so phones and the TV keep it in
# their cache across live refreshes instead of fetching it again each time;
# a new photo is a new link.
class PlayerPhotosController < ApplicationController
  WINDOW = 6.hours

  # Valid for 6 to 12 hours from now, and the same string all window long.
  def self.link_id(player, now: Time.current)
    expires_at = Time.zone.at((now.to_i / WINDOW.to_i + 2) * WINDOW.to_i)
    player.signed_id(purpose: :photo, expires_at: expires_at)
  end

  def show
    player = Player.find_signed(params[:signed_id], purpose: :photo)
    return not_found unless player&.photo_saved? && showable?(player.game)

    blob = player.photo.blob
    response.headers["Cache-Control"] = "private, max-age=#{WINDOW.to_i}, immutable"
    send_data blob.download, type: blob.content_type, disposition: "inline"
  end

  private

  def showable?(game)
    !game.completed? || game.updated_at > User::RESULTS_VISIBLE_FOR.ago
  end
end
