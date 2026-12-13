# Checks win conditions after any state change. Neutral roles are checked
# first: a Jester voted out wins even if the same elimination would also
# hand Mafia parity. Any win completes the game.
module GameOutcome
  def self.check!(game)
    winner = winning_team(game)
    return nil unless winner

    # The phase the game ended in is recorded so PhaseReopener knows what to unwind.
    ended_phase = game.status
    game.update!(status: :completed, winning_team: winner)
    game.log_event!(
      event_type: "game_ended",
      description: game.t("events.game_over", team: game.t("winners.#{winner}")),
      public: true,
      phase: ended_phase
    )
    winner
  end

  def self.winning_team(game)
    roles = game.roles_in_play.sort_by { |role| role.team == :neutral ? 0 : 1 }
    role = roles.find { |r| r.win_condition_met?(game) }
    return (role.team == :neutral ? role.key : role.team.to_s) if role

    "town" if Roles.town_wins?(game)
  end
end
