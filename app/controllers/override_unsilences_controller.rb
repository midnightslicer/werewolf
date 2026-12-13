# GM manual override: lift a player's Silenced badge (mis-recorded punch,
# house rule pardon). Recorded as an explicit "unsilenced" override — not
# just clearing a GM silence — so it also masks a role-inflicted silence
# for the rest of the day.
class OverrideUnsilencesController < GmController
  def create
    game = current_user.games.find(params[:game_id])

    unless game.night? || game.dawn? || game.day? || game.voting?
      redirect_to game, alert: t("flash.override_unsilences.active_only")
      return
    end

    player = game.players.alive.find_by(id: params[:player_id])
    unless player
      redirect_to game, alert: t("flash.override_unsilences.pick_living")
      return
    end

    Game.transaction do
      player.update!(silence_override: "unsilenced")
      game.log_event!(event_type: "player_unsilenced",
        description: game.t("events.gm_unsilenced", name: player.name), public: false)
    end

    redirect_to game, notice: t("flash.override_unsilences.unsilenced", name: player.name)
  end
end
