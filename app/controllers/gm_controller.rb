# Every page for running a game: signed in, and only your own games. Someone
# else's game is a 404 (current_user.games.find), never a 403.
class GmController < ApplicationController
  before_action :authenticate_user!
end
