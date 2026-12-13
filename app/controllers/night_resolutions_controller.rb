class NightResolutionsController < GmController
  def create
    game = current_user.games.find(params[:game_id])
    group_keys, solo_keys = Roles::REGISTRY.keys.partition { |key| !Roles::REGISTRY[key].independent_actors? }
    targets = params.fetch(:targets, {})
      .permit(*group_keys, **solo_keys.index_with { {} }).to_h

    result = NightResolver.new(game).resolve!(targets)
    if result.ok
      redirect_to game, notice: t("flash.night_resolutions.resolved")
    else
      redirect_to game, alert: result.error
    end
  end
end
