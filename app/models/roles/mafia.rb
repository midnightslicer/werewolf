module Roles
  class Mafia < Base
    def self.team = :mafia
    def self.night_action_type = "kill"

    def self.resolve_night(night, action)
      night.kill(action.target_player)
    end

    def self.win_condition_met?(game)
      alive = game.players.alive.to_a
      mafia_count = alive.count { |p| p.role_class.team == :mafia }
      return false if mafia_count.zero?

      mafia_count >= alive.count - mafia_count
    end

    def self.suggested_count(player_count) = [ player_count / 4, 1 ].max
  end
end
