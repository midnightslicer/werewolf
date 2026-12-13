# The game engine's tables, from Mafia (github.com/midnightslicer/mafia),
# plus what Werewolf adds: the game's flavor (werewolf or mafia words), its
# join code, and the phones that claimed players' seats.
class CreateGames < ActiveRecord::Migration[8.1]
  def change
    create_table :games do |t|
      t.references :user, null: false, foreign_key: true
      t.string :name, null: false
      # setup, night, day, voting, completed, dawn (Game.statuses)
      t.integer :status, null: false, default: 0
      t.integer :day_number, null: false, default: 0
      # What the TV shows when someone dies: never, on_death, on_vote.
      t.string :role_reveal, null: false, default: "never"
      # werewolf or mafia: only the words differ, never the rules.
      t.string :flavor, null: false, default: "werewolf"
      # Four letters players type at /play. Unique among unfinished games.
      t.string :join_code
      t.string :winning_team
      t.timestamps
    end
    add_index :games, :join_code

    create_table :players do |t|
      t.references :game, null: false, foreign_key: true
      t.string :name, null: false
      t.string :role_key
      t.boolean :alive, null: false, default: true
      t.integer :seat_number, null: false
      t.integer :eliminated_on_day
      # night_kill, day_vote, gm_override
      t.string :eliminated_how
      # silenced or unsilenced, for the rest of the day (GM override)
      t.string :silence_override
      # One-use abilities the GM handed back (Roles::Base.one_use_ability)
      t.integer :ability_restores, null: false, default: 0
      # SHA-256 of the phone's device token, once a phone claims this seat.
      t.string :claim_digest
      t.timestamps
    end
    add_index :players, [ :game_id, :seat_number ], unique: true
    add_index :players, [ :game_id, :claim_digest ], unique: true

    create_table :night_actions do |t|
      t.references :game, null: false, foreign_key: true
      t.integer :day_number, null: false
      t.references :actor_player, null: false, foreign_key: { to_table: :players }
      t.string :action_type, null: false
      t.references :target_player, foreign_key: { to_table: :players }
      t.timestamps
    end

    # One ballot per living player per day. No target: a skip.
    create_table :votes do |t|
      t.references :game, null: false, foreign_key: true
      t.integer :day_number, null: false
      t.references :voter_player, null: false, foreign_key: { to_table: :players }
      t.references :target_player, foreign_key: { to_table: :players }
      t.boolean :mayor_decree, null: false, default: false
      t.timestamps
    end
    add_index :votes, [ :game_id, :day_number, :voter_player_id ], unique: true

    create_table :game_events do |t|
      t.references :game, null: false, foreign_key: true
      t.integer :day_number, null: false
      t.string :phase
      t.string :event_type, null: false
      t.text :description, null: false
      t.boolean :public, null: false, default: false
      t.timestamps
    end
  end
end
