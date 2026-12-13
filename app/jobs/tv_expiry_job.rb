# Runs User::RESULTS_VISIBLE_FOR after a game ends, to move an open TV off
# its results and back to waiting. Idempotent: it just re-renders whatever
# User#tv_game is by then.
class TvExpiryJob < ApplicationJob
  def perform(user)
    user.broadcast_tv
  end
end
