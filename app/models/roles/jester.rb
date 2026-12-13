module Roles
  class Jester < Base
    def self.team = :neutral

    # Jester wins (and ends the game) the moment they're voted out by day
    # vote. Dying at night is just a loss — no win condition.
    def self.win_condition_met?(game)
      game.players.where(role_key: key).any? { |p| p.eliminated_how == "day_vote" }
    end
  end
end
