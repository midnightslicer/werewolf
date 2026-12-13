module Roles
  # Mafia-aligned role-blocker: picks one player each night; that player's
  # own night action is stopped from firing that night. Not a kill — the
  # sabotage is invisible to the town (the target's action is recorded on
  # the GM form as normal but silently fails; a GM-only event explains why).
  #
  # The silence is marked in night.memo only when the Silencer's own action
  # actually resolves — never derived from the NightAction row — so if the
  # Silencer's action is itself cancelled first (e.g. Grandma shoots the
  # visiting Silencer), the silence correctly never takes effect.
  class Silencer < Base
    def self.team = :mafia
    def self.night_action_type = "silence"
    def self.night_priority = 5 # before protections (10): the silence must land before any action it blocks

    def self.resolve_night(night, action)
      target = action.target_player
      return if target.nil?

      night.memo[[ :silenced, target.id ]] = true
    end

    def self.intercept_night_action(night, action)
      actor = action.actor_player
      return false unless actor && night.memo[[ :silenced, actor.id ]]

      night.game.log_event!(
        event_type: "action_silenced",
        description: night.game.t("roles.silencer.action_blocked", name: actor.name),
        public: false
      )
      true
    end
  end
end
