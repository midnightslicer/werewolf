# "New game, same players": the same table in the same seats, ready to deal.
# Phones that had claimed a seat keep it (the claim comes along), and so do
# the players' photos, so nobody has to join again.
class RematchesController < GmController
  def create
    original = current_user.games.find(params[:game_id])

    unless original.completed?
      redirect_to original, alert: t("flash.rematches.not_completed")
      return
    end

    new_game = nil
    Game.transaction do
      new_game = current_user.games.create!(
        name: original.name,
        role_reveal: original.role_reveal,
        flavor: original.flavor
      )
      new_game.seat_players_from!(original)
    end
    new_game.broadcast_tv
    original.send_phones_along

    redirect_to new_game, notice: t("flash.rematches.created")
  end
end
