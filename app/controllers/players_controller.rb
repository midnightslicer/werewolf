# The GM's table during setup: add people (they can also add themselves
# from their phones, PlaysController), set a role by hand, remove someone,
# and free a seat a phone claimed by mistake.
class PlayersController < GmController
  before_action :set_game

  def create
    unless @game.setup?
      redirect_to @game, alert: t("flash.players.setup_only_add")
      return
    end

    player = @game.players.new(player_params)

    if player.save
      @game.broadcast_tv
      redirect_to @game, notice: t("flash.players.joined", name: player.name)
    else
      redirect_to @game, alert: player.errors.full_messages.to_sentence
    end
  end

  def update
    player = @game.players.find(params[:id])

    unless @game.setup?
      redirect_to @game, alert: t("flash.players.setup_only_change")
      return
    end

    if player.update(player_params)
      redirect_to @game, notice: t("flash.players.role_set", name: player.name, role: player.role_name || t("flash.players.unassigned"))
    else
      redirect_to @game, alert: player.errors.full_messages.to_sentence
    end
  end

  def destroy
    unless @game.setup?
      redirect_to @game, alert: t("flash.players.setup_only_remove")
      return
    end

    player = @game.players.find(params[:id])
    player.destroy!
    @game.broadcast_tv
    redirect_to @game, notice: t("flash.players.removed", name: player.name), status: :see_other
  end

  # DELETE /games/:game_id/players/:id/claim: the phone holding this seat
  # lets go of it (its card goes blank there), so another phone can claim it.
  def unclaim
    player = @game.players.find(params[:id])
    player.update!(claim_digest: nil, claim_pending: false)
    redirect_to @game, notice: t("flash.players.unclaimed", name: player.name), status: :see_other
  end

  # PATCH /games/:game_id/players/:id/claim: the GM says the phone that just
  # took this seat really is that person, so it may show their role.
  def approve_claim
    player = @game.players.find(params[:id])
    player.update!(claim_pending: false) if player.claimed?
    redirect_to @game, notice: t("flash.players.approved", name: player.name), status: :see_other
  end

  private

  def set_game
    @game = current_user.games.find(params[:game_id])
  end

  def player_params
    params.expect(player: [ :name, :role_key ])
  end
end
