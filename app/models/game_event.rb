class GameEvent < ApplicationRecord
  belongs_to :game

  validates :day_number, presence: true
  validates :event_type, presence: true
  validates :description, presence: true

  scope :public_events, -> { where(public: true) }
  scope :chronological, -> { order(:created_at, :id) }
end
