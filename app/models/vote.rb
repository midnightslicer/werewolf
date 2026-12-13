class Vote < ApplicationRecord
  belongs_to :game
  belongs_to :voter_player, class_name: "Player"
  belongs_to :target_player, class_name: "Player", optional: true # nil = abstain

  validates :day_number, presence: true
  validates :voter_player_id, uniqueness: { scope: [ :game_id, :day_number ] }
end
