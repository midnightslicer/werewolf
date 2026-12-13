class VoteResolutionsController < GmController
  def create
    game = current_user.games.find(params[:game_id])
    ballots = params.fetch(:ballots, {}).permit(*game.players.alive.ids.map(&:to_s), :mayor_decree).to_h

    result = VoteResolver.new(game).resolve!(ballots)
    if result.ok
      redirect_to game, notice: game.completed? ? t("flash.vote_resolutions.vote_ended_game") : t("flash.vote_resolutions.resolved", day: game.day_number)
    else
      redirect_to game, alert: result.error
    end
  end
end
