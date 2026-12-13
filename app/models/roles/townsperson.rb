module Roles
  class Townsperson < Base
    def self.team = :town
    # suggested_count stays 0: Roles.suggested_distribution fills leftover
    # seats with Townspeople.
  end
end
