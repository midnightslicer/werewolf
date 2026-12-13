class GameStartsController < GmController
  def create
    @game = current_user.games.find(params[:game_id])

    unless @game.setup?
      redirect_to @game, alert: t("flash.game_starts.already_started")
      return
    end

    if current_user.games.active.exists?
      redirect_to @game, alert: t("flash.game_starts.another_active")
      return
    end

    if @game.players.count < 3
      redirect_to @game, alert: t("flash.game_starts.need_players")
      return
    end

    if @game.players.where(role_key: nil).exists?
      redirect_to @game, alert: t("flash.game_starts.need_roles")
      return
    end

    Game.transaction do
      @game.update!(status: :night, day_number: 1)
      @game.log_event!(event_type: "game_started", description: @game.t("events.game_started"), public: true, phase: "night")
    end

    redirect_to @game, notice: t("flash.game_starts.started")
  end
end
