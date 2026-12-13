# GM manual override: hand back a player's spent one-use role ability
# (Vigilante bullet, Grandma shell, Mayor decree). Each restore offsets
# one recorded spend, so history stays intact and reopen-refunds keep
# working; the button only applies while the ability is actually spent.
class OverrideRestorationsController < GmController
  def create
    game = current_user.games.find(params[:game_id])

    unless game.night? || game.dawn? || game.day? || game.voting?
      redirect_to game, alert: t("flash.override_restorations.active_only")
      return
    end

    player = game.players.alive.find_by(id: params[:player_id])
    unless player&.one_use_ability
      redirect_to game, alert: t("flash.override_restorations.pick_one_use")
      return
    end

    if player.one_use_available?
      redirect_to game, alert: t("flash.override_restorations.not_spent", name: player.name)
      return
    end

    Game.transaction do
      player.increment!(:ability_restores)
      game.log_event!(event_type: "ability_restored",
        description: game.t("events.gm_restored", name: player.name), public: false)
    end

    redirect_to game, notice: t("flash.override_restorations.restored", name: player.name)
  end
end
