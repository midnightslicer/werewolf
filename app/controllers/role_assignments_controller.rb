# Deals roles randomly from GM-chosen counts. Only hard rule: total
# assigned == total players. Unbalanced setups warn but are allowed.
class RoleAssignmentsController < GmController
  def create
    @game = current_user.games.find(params[:game_id])

    unless @game.setup?
      redirect_to @game, alert: t("flash.role_assignments.setup_only")
      return
    end

    counts = role_counts
    total = counts.values.sum

    if total != @game.players.count
      redirect_to @game, alert: t("flash.role_assignments.count_mismatch", total: total, expected: @game.players.count)
      return
    end

    deck = counts.flat_map { |key, count| [ key ] * count }.shuffle
    Game.transaction do
      @game.players.shuffle.each_with_index do |player, index|
        player.update!(role_key: deck[index])
      end
    end

    redirect_to @game, notice: t("flash.role_assignments.dealt")
  end

  private

  def role_counts
    params.fetch(:counts, {}).permit(*Roles::REGISTRY.keys).to_h
      .transform_values(&:to_i).select { |key, count| count.positive? }
  end
end
