module Roles
  class Doctor < Base
    def self.team = :town
    def self.night_action_type = "protect"
    def self.night_priority = PROTECTION_PRIORITY # protections land before kills resolve

    # Doctors don't confer: each protects on their own.
    def self.independent_actors? = true

    def self.resolve_night(night, action)
      night.protect(action.target_player)
    end

    def self.suggested_count(player_count) = 1
  end
end
