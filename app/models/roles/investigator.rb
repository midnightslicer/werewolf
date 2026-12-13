module Roles
  class Investigator < Base
    def self.team = :town
    def self.night_action_type = "investigate"

    def self.suggested_count(player_count) = player_count >= 6 ? 1 : 0
    # No resolve_night: the investigation has no in-game consequences. The
    # action is recorded for the GM event log; the GM answers the
    # Investigator directly ("yes, mafia" / "no, not mafia").
  end
end
