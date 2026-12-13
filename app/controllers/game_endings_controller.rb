# GM escape hatch: ends an in-progress game without a winner, freeing the
# account to start another (only one game may be in progress at a time).
class GameEndingsController < GmController
  def create
    @game = current_user.games.find(params[:game_id])

    unless @game.active?
      redirect_to @game, alert: t("flash.game_endings.not_active")
      return
    end

    Game.transaction do
      # Capture the phase before completing so PhaseReopener knows what to
      # unwind (same as GameOutcome.check!).
      ended_phase = @game.status
      @game.update!(status: :completed)
      @game.log_event!(event_type: "game_ended", description: @game.t("events.game_ended_by_gm"), public: true, phase: ended_phase)
    end

    redirect_to @game, notice: t("flash.game_endings.ended")
  end
end
