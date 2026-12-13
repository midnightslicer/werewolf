module GamesHelper
  # Soft warnings only: the GM can house-rule any deal they like.
  def role_setup_warnings(game)
    players = game.players.to_a
    return [] if players.empty? || players.any? { |p| p.role_key.nil? }

    evil = players.count { |p| p.role_class.team == :mafia }
    warnings = []
    warnings << game.t("setup_warnings.no_mafia") if evil.zero?
    warnings << game.t("setup_warnings.mafia_majority", count: evil) if evil.positive? && evil >= players.count - evil
    warnings
  end
end
