module Roles
  # Does nothing at night — but keeps a one-shot shotgun by the door. The
  # first player to visit her (target her with any night action, friend or
  # foe) gets shot: they die a normal night kill and their action is
  # cancelled. The shot respects Doctor protection (a protected visitor
  # survives, but their action is still interrupted and the shell is
  # spent). Once fired she's an ordinary townsperson.
  #
  # "Spent" is derived from the recorded actions: any visit on an earlier
  # night means the shotgun already fired, so reopening a night reloads it
  # automatically. A second visitor on the same night finds it empty. The
  # GM can hand back a spent shell via ability_restores (one restore per
  # recorded visit — see Base.one_use_ability).
  class Grandma < Base
    def self.team = :town
    def self.one_use_ability = :shot

    def self.intercept_night_action(night, action)
      grandma = action.target_player
      return false unless grandma&.role_key == key && grandma.reload.alive?
      return false unless shotgun_loaded?(night, grandma)

      night.memo[[ :shotgun_fired, grandma.id ]] = true
      night.game.log_event!(
        event_type: "shotgun_fired",
        description: night.game.t("roles.grandma.shot_visitor", grandma: grandma.name, visitor: action.actor_player.name),
        public: false
      )
      night.kill(action.actor_player)
      true
    end

    def self.shotgun_loaded?(night, grandma)
      return false if night.memo[[ :shotgun_fired, grandma.id ]]

      one_use_available?(night.game, grandma)
    end

    def self.one_use_available?(game, grandma)
      visits = game.night_actions.where("day_number < ?", game.day_number)
        .where(target_player: grandma).count
      visits <= grandma.ability_restores
    end
  end
end
