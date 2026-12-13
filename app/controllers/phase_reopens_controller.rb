class PhaseReopensController < GmController
  def create
    game = current_user.games.find(params[:game_id])

    result = PhaseReopener.new(game).reopen!
    if result.ok
      redirect_to game, notice: t("flash.phase_reopens.reopened", phase: result.reopened)
    else
      redirect_to game, alert: result.error
    end
  end
end
