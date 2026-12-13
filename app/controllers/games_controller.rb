class GamesController < GmController
  before_action :set_game, only: %i[show edit update destroy]

  # The GM's screen follows the game without reloading: players joining from
  # their phones, a second device moving the phase on (Game#broadcast_to_gm).
  # Morph, so the page patches in place and half-typed fields stay.
  def index
    @active_games = current_user.games.unfinished.includes(:players).order(updated_at: :desc)
    @past_games = current_user.games.completed.includes(:players).order(updated_at: :desc).limit(50)
  end

  def show
  end

  def new
    @game = current_user.games.new(flavor: current_user.games.order(:created_at).last&.flavor || "werewolf",
                                   name: default_name)
    @previous = current_user.games.latest_with_players
  end

  def create
    @game = current_user.games.new(game_params)
    # "Same people as last time": the GM's own game, or nobody.
    @previous = current_user.games.find_by(id: params[:bring_players_from].presence)

    saved = Game.transaction do
      @game.save && (@previous.nil? || @game.seat_players_from!(@previous) || true)
    end
    if saved
      @game.broadcast_tv
      @previous&.send_phones_along
      redirect_to @game, notice: t("flash.games.created", name: @game.name)
    else
      @previous = current_user.games.latest_with_players
      render :new, status: :unprocessable_content
    end
  end

  def edit
  end

  def update
    if @game.update(game_params)
      @game.broadcast_tv
      redirect_to @game, notice: t("flash.games.updated")
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    if @game.active?
      redirect_to @game, alert: t("flash.games.cannot_delete_active")
      return
    end

    @game.destroy!
    current_user.broadcast_tv
    redirect_to games_path, notice: t("flash.games.deleted", name: @game.name), status: :see_other
  end

  private

  def set_game
    @game = current_user.games.find(params[:id])
  end

  def game_params
    params.expect(game: [ :name, :role_reveal, :flavor ])
  end

  # "Saturday night", so the GM can just tap Create.
  def default_name
    t("games.new.default_name", day: l(Date.current, format: "%A"))
  end
end
