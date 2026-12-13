class PhaseAdvancesController < GmController
  def create
    game = current_user.games.find(params[:game_id])

    if game.dawn?
      # Results were announced; win conditions apply as they go public.
      GameOutcome.check!(game)
      if game.completed?
        redirect_to game, notice: t("flash.phase_advances.night_ended_game")
      else
        game.update!(status: :day)
        redirect_to game, notice: t("flash.phase_advances.day_begins", day: game.day_number)
      end
    elsif game.day?
      game.update!(status: :voting)
      redirect_to game, notice: t("flash.phase_advances.voting_open")
    else
      redirect_to game, alert: t("flash.phase_advances.nothing")
    end
  end
end
