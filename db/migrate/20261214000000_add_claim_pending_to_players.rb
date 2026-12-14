# A phone that takes a seat after the game has started waits for the GM to
# say it's really that person before it shows the seat's role.
class AddClaimPendingToPlayers < ActiveRecord::Migration[8.1]
  def change
    add_column :players, :claim_pending, :boolean, default: false, null: false
  end
end
