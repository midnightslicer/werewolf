# GM manual override: give a living player the Silenced badge outside the
# normal role flow (house rule, table penalty). Like a role-inflicted
# silence, it lasts until the next night begins; the cause stays hidden
# from the town.
class OverrideSilencesController < GmController
  def create
    game = current_user.games.find(params[:game_id])

    unless game.night? || game.dawn? || game.day? || game.voting?
      redirect_to game, alert: t("flash.override_silences.active_only")
      return
    end

    player = game.players.alive.find_by(id: params[:player_id])
    unless player
      redirect_to game, alert: t("flash.override_silences.pick_living")
      return
    end

    Game.transaction do
      player.update!(silence_override: "silenced")
      game.log_event!(event_type: "player_silenced",
        description: game.t("events.gm_silenced", name: player.name), public: false)
    end

    redirect_to game, notice: t("flash.override_silences.silenced", name: player.name)
  end
end
