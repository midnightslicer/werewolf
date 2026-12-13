module Roles
  # Does nothing at night — but is wired to blow. Any night action that
  # targets a living Bomb sets it off: the explosion kills the visitor and
  # the Bomb itself (both through night.kill, so death announcements,
  # Doctor protection, and phase-reopen revival all behave like any night
  # kill) and the visitor's action is cancelled. Even a Doctor "protecting"
  # the Bomb touches it and gets caught in the blast.
  #
  # The Bomb only detonates once a night: it normally dies in its own
  # explosion, and night.memo covers the corner case where a protection
  # keeps it standing so a second same-night visitor isn't blown up too.
  # A Bomb that somehow survives its explosion is live again next night.
  class Bomb < Base
    def self.team = :town

    def self.intercept_night_action(night, action)
      bomb = action.target_player
      return false unless bomb&.role_key == key && bomb.reload.alive?
      return false if night.memo[[ :exploded, bomb.id ]]

      night.memo[[ :exploded, bomb.id ]] = true
      night.game.log_event!(
        event_type: "bomb_exploded",
        description: night.game.t("roles.bomb.exploded", bomb: bomb.name, visitor: action.actor_player.name),
        public: false
      )
      night.kill(action.actor_player)
      night.kill(bomb)
      true
    end
  end
end
