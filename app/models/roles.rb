module Roles
  # All playable roles, keyed by role key. Order controls display order on
  # the setup screen. Adding a role = new file in app/models/roles/ + one
  # entry here + locale keys (see docs/adding-a-role.md).
  REGISTRY = [
    Townsperson,
    Mafia,
    Doctor,
    Investigator,
    Jester,
    Boxer,
    Grandma,
    Bomb,
    Veteran,
    Vigilante,
    Silencer,
    Mayor
  ].index_by(&:key).freeze

  # Town wins when no mafia remain alive.
  def self.town_wins?(game)
    game.players.alive.none? { |p| p.role_class.team == :mafia }
  end

  # Default deal: each role suggests its own count (Role.suggested_count);
  # leftover seats become Townspeople.
  def self.suggested_distribution(player_count)
    return {} if player_count < 3

    counts = REGISTRY.transform_values { |role| role.suggested_count(player_count) }
    counts[Townsperson.key] = player_count - counts.values.sum
    counts.reject { |_, count| count <= 0 }
  end
end
