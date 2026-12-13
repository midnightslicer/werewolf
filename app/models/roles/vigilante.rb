module Roles
  # A townsperson with a gun and exactly one bullet. At night they may
  # shoot one player — an ordinary night kill, so Doctor protection, death
  # announcements, and reopen-revive all apply — hoping to hit mafia but
  # able to hit anyone. Once the bullet is spent they're plain town.
  #
  # "Spent" is derived from the recorded actions: a targeted shoot on an
  # earlier night means the bullet is gone, so the GM night form stops
  # prompting (night_action_available?) and reopening that night refunds
  # the bullet automatically. Leaving the prompt blank keeps the bullet.
  # A shot cancelled by an interceptor (Grandma) is still a recorded
  # targeted action, so it spends the bullet. The GM can hand back a spent
  # bullet via ability_restores (see Base.one_use_ability).
  class Vigilante < Base
    def self.team = :town
    def self.night_action_type = "shoot"
    def self.one_use_ability = :shot

    def self.resolve_night(night, action)
      night.kill(action.target_player)
    end

    def self.night_action_available?(game) = one_use_available?(game)

    # The Vigilante is a group role (one collective shot), so spent shots
    # and GM restores are both counted across every holder of the role.
    def self.one_use_available?(game, player = nil)
      shots = game.night_actions.where("day_number < ?", game.day_number)
        .where(action_type: night_action_type).where.not(target_player: nil)
        .count
      shots <= game.players.where(role_key: key).sum(:ability_restores)
    end
  end
end
