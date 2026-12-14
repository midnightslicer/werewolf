# Players' phones, no account needed (like typing a party game's room code):
#
#   /play         type the game's four-letter code
#   /play/KQWX    tap your name (or, during setup, add yourself), then your
#                 card: your role, covered until you tap it, with its rules
#
# A phone is known by a random device token in a signed, permanent cookie.
# Claiming a seat stores only the token's SHA-256 on the player
# (Player#claim_digest). One seat per phone per game, one phone per seat;
# the GM can free a seat (PlayersController#unclaim).
#
# The one rule: a phone only ever sees its own seat's role. Nothing here
# renders another player's role, and the card's live stream is named by the
# seat's claim (Player#card_stream).
class PlaysController < ApplicationController
  DEVICE_COOKIE = :device

  # Guessing codes is slow on purpose. Typing a code and opening /play/XXXX
  # count together.
  rate_limit to: 20, within: 1.minute, only: %i[find show], name: "play-code", with: -> {
    redirect_to new_play_path, alert: t("plays.flash.too_many")
  }
  rate_limit to: 20, within: 1.minute, only: %i[claim join photo leave], name: "play-seat", with: -> {
    redirect_to new_play_path, alert: t("plays.flash.too_many")
  }

  before_action :set_game, except: %i[new find]
  before_action :set_me, except: %i[new find]

  layout "play"

  def new
    # Back on /play with a seat in a game still going: straight to the card.
    @recent = recent_game
  end

  def find
    game = Game.find_by_join_code(params[:code])
    if game
      redirect_to play_path(game.join_code)
    else
      redirect_to new_play_path(code: params[:code].to_s.upcase.first(8)),
        alert: t("plays.flash.no_game", code: params[:code].to_s.upcase.strip.first(8))
    end
  end

  def show
    # The GM has moved on to a new game: go there. To this phone's seat if
    # it was brought along (a rematch, or "bring the people"), where it
    # waits for the first night; otherwise to the join page.
    if (next_game = next_game_for_phone)
      redirect_to play_path(next_game.join_code)
      return
    end
    return if @me

    @open_seats = @game.players.where(claim_digest: nil).with_attached_photo
    @player = @game.players.new
  end

  # "That's me": take an open seat.
  def claim
    if @me
      redirect_to play_path(@game.join_code)
      return
    end

    player = @game.players.find_by(id: params[:player_id])
    # Once roles are dealt and the game is going, anyone could type the code
    # and tap someone else's name to read their role: the GM says it's
    # really them first.
    pending = !@game.setup?
    taken = player && Player.where(id: player.id, claim_digest: nil)
      .update_all(claim_digest: device_digest, claim_pending: pending, updated_at: Time.current)
    if taken == 1
      player.reload
      @game.broadcast_to_gm
      @game.broadcast_tv
      notice = pending ? t("plays.flash.ask_gm", name: player.name) : t("plays.flash.welcome", name: player.name)
      redirect_to play_path(@game.join_code), notice: notice
    else
      redirect_to play_path(@game.join_code), alert: t("plays.flash.seat_taken")
    end
  end

  # Not on the GM's list yet: add yourself (setup only).
  def join
    if @me
      redirect_to play_path(@game.join_code)
      return
    end
    unless @game.setup?
      redirect_to play_path(@game.join_code), alert: t("plays.flash.started")
      return
    end

    @player = @game.players.new(name: params.dig(:player, :name), photo: params.dig(:player, :photo).presence,
                                claim_digest: device_digest)
    begin
      @player.save
    rescue ActiveRecord::RecordNotUnique
      # Two phones joining at once took the same seat (or this phone
      # already holds one): try once more for a fresh seat.
      @player.seat_number = nil
      @player.save rescue ActiveRecord::RecordNotUnique
    end
    if @player.persisted?
      @game.broadcast_to_gm
      @game.broadcast_tv
      redirect_to play_path(@game.join_code), notice: t("plays.flash.welcome", name: @player.name)
    else
      @open_seats = @game.players.where(claim_digest: nil).with_attached_photo
      render :show, status: :unprocessable_content
    end
  end

  # A new face (or none) for your seat.
  def photo
    return redirect_to(play_path(params[:code])) unless @me

    if @me.update(params.expect(player: [ :photo, :remove_photo ]))
      @game.broadcast_to_gm
      @game.broadcast_tv
      redirect_to play_path(@game.join_code), notice: t("plays.flash.photo_saved")
    else
      redirect_to play_path(@game.join_code), alert: @me.errors.full_messages.to_sentence
    end
  end

  # "That's not me": give the seat back.
  def leave
    if @me
      @me.update!(claim_digest: nil, claim_pending: false)
      @game.broadcast_to_gm
    end
    redirect_to play_path(@game.join_code), notice: t("plays.flash.left"), status: :see_other
  end

  private

  def set_game
    @game = Game.find_by_join_code(params[:code])
    return if @game

    redirect_to new_play_path, alert: t("plays.flash.no_game", code: params[:code].to_s.upcase)
  end

  def set_me
    @me = @game.players.find_by(claim_digest: device_digest)
  end

  # The phone's token, made the first time it's needed. httponly: no script
  # on the page can read it.
  def device_token
    cookies.signed[DEVICE_COOKIE].presence || begin
      token = SecureRandom.urlsafe_base64(32)
      cookies.permanent.signed[DEVICE_COOKIE] = { value: token, httponly: true, same_site: :lax }
      token
    end
  end

  def device_digest
    @device_digest ||= Player.digest_device(device_token)
  end

  # This GM's newer, unfinished game in which this phone holds a seat; or,
  # once this game is off the TV, the newer game the TV shows for joining.
  def next_game_for_phone
    newer = @game.user.games.unfinished.where(created_at: @game.created_at..).where.not(id: @game.id)
    token = cookies.signed[DEVICE_COOKIE]
    seated = token.present? &&
      newer.joins(:players).where(players: { claim_digest: Player.digest_device(token) }).order(created_at: :desc).first
    return seated if seated

    on_tv = @game.user.tv_game
    on_tv if on_tv && on_tv != @game && on_tv.setup? && newer.exists?(on_tv.id)
  end

  # The newest unfinished game this phone holds a seat in.
  def recent_game
    token = cookies.signed[DEVICE_COOKIE]
    return if token.blank?

    Player.joins(:game).merge(Game.unfinished).where(claim_digest: Player.digest_device(token))
      .order(updated_at: :desc).first&.game
  end

  # A player's phone speaks its own browser's language; the GM's when the
  # browser's isn't one the app has.
  def switch_locale(&)
    gm = Game.find_by_join_code(params[:code])&.user
    I18n.with_locale(browser_locale || gm&.locale.presence || I18n.default_locale, &)
  end
end
