# Seat order: the GM puts people in the order they sit round the table, by
# dragging (desktop) or tapping each person in turn (phones). Every list
# (night, voting, TV) follows it. Works during setup and mid-game.
class SeatingsController < GmController
  def update
    game = current_user.games.find(params[:game_id])
    game.arrange_seats!(Array(params[:ids] || params[:order]))
    respond_to do |format|
      format.html { redirect_to game, notice: t("flash.seatings.saved") }
      format.json { head :no_content }
    end
  end
end
