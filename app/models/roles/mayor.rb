module Roles
  # No night action — the Mayor's power is at the ballot box. Once per
  # game, the Mayor may issue a decree during voting: their chosen target
  # is eliminated regardless of the tally. The GM invokes it with a
  # checkbox on the Mayor's ballot row; a decree with an abstain ballot
  # does nothing and doesn't spend the power.
  #
  # "Spent" is derived from the recorded votes: a Vote row flagged
  # mayor_decree on an *earlier* day means the decree already happened.
  # Current-day rows don't count — during a voting phase they only exist
  # when the phase was reopened (kept for the pre-filled form), so the
  # decree is restored automatically — same pattern as Grandma's shotgun
  # shell and the Vigilante's bullet.
  class Mayor < Base
    def self.team = :town
    def self.one_use_ability = :decree

    # The decree can be invoked while a living player holds the role and
    # no recorded vote from an earlier day has spent it. Used by the
    # voting form (to show the checkbox) and by VoteResolver (to honor
    # the flag). The GM can hand back a spent decree via ability_restores
    # (see Base.one_use_ability).
    def self.decree_available?(game)
      game.players.alive.exists?(role_key: key) && one_use_available?(game)
    end

    def self.one_use_available?(game, player = nil)
      decrees = game.votes.where("day_number < ?", game.day_number)
        .where(mayor_decree: true).count
      decrees <= game.players.where(role_key: key).sum(:ability_restores)
    end
  end
end
