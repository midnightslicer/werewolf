# GM manual override: mark a player eliminated outside the normal
# night/vote flow (player left, real-life issue, house rule).
class OverrideEliminationsController < GmController
  def create
    game = current_user.games.find(params[:game_id])

    unless game.night? || game.dawn? || game.day? || game.voting?
      redirect_to game, alert: t("flash.override_eliminations.active_only")
      return
    end

    player = game.players.alive.find_by(id: params[:player_id])
    unless player
      redirect_to game, alert: t("flash.override_eliminations.pick_living")
      return
    end

    Game.transaction do
      player.eliminate!(how: "gm_override")
      description = game.t("events.gm_removed", name: player.name)
      description += " #{game.t('events.role_reveal', role: player.role_name)}" if game.reveal_role_for?(player)
      game.log_event!(event_type: "player_died", description: description, public: true)
      GameOutcome.check!(game)
    end

    redirect_to game, notice: t("flash.override_eliminations.eliminated", name: player.name)
  end
end
