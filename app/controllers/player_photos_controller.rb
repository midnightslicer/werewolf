# Players' photos for pages without sign-in (the TV, players' phones).
# Active Storage's own links need sign-in (config/initializers/active_storage),
# so these pages link here instead: a signed id that expires (Player#photo_url
# in PlayersHelper), for a game that's still being played or just ended.
class PlayerPhotosController < ApplicationController
  LINK_LIFETIME = 12.hours

  def show
    player = Player.find_signed(params[:signed_id], purpose: :photo)
    return not_found unless player&.photo_saved? && showable?(player.game)

    blob = player.photo.blob
    response.headers["Cache-Control"] = "private, max-age=3600"
    send_data blob.download, type: blob.content_type, disposition: "inline"
  end

  private

  def showable?(game)
    !game.completed? || game.updated_at > User::RESULTS_VISIBLE_FOR.ago
  end
end
