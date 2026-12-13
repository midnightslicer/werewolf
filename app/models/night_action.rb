class NightAction < ApplicationRecord
  belongs_to :game
  belongs_to :actor_player, class_name: "Player"
  belongs_to :target_player, class_name: "Player", optional: true

  validates :day_number, presence: true
  validates :action_type, presence: true
end
