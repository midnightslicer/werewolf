class CreateUsersAndSignIn < ActiveRecord::Migration[8.1]
  def change
    # Everyone with an account runs games of their own (a game master, GM).
    # Players at the table need no account: they join a game with its code.
    create_table :users do |t|
      # Devise
      t.string :email, null: false, default: ""
      t.string :encrypted_password, null: false, default: ""
      t.string :reset_password_token
      t.datetime :reset_password_sent_at
      t.datetime :remember_created_at
      t.string :remember_token
      # Rotated to end every session (User#sign_out_everywhere!).
      t.string :session_token

      t.string :first_name, null: false
      t.string :last_name
      t.string :color, null: false, default: "#6366f1"
      # The TV screen's address: /watch/<username>.
      t.string :username, null: false
      # en or es; blank follows the browser.
      t.string :locale
      # admin: runs the whole server (people, invitations, settings, backups).
      t.boolean :admin, null: false, default: false
      # The version whose "What's new" they last closed (AppVersion).
      t.string :last_seen_version

      # Passkeys and two-step verification
      t.string :webauthn_id
      t.text :otp_secret
      t.datetime :otp_enabled_at
      t.integer :otp_last_used_step
      t.text :otp_recovery_codes

      t.timestamps
    end
    add_index :users, :email, unique: true
    add_index :users, :username, unique: true
    add_index :users, :reset_password_token, unique: true
    add_index :users, :webauthn_id, unique: true

    create_table :passkeys do |t|
      t.references :user, null: false, foreign_key: true
      t.string :external_id, null: false
      t.binary :public_key, null: false
      t.integer :algorithm, null: false
      t.integer :sign_count, null: false, default: 0
      t.string :transports
      t.boolean :backed_up, null: false, default: false
      t.string :name, null: false
      t.datetime :last_used_at
      t.timestamps
    end
    add_index :passkeys, :external_id, unique: true

    # Invitations are to the app: there are no groups to join.
    create_table :invitations do |t|
      t.references :invited_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :email
      t.string :note
      t.string :token, null: false
      t.datetime :expires_at, null: false
      t.datetime :accepted_at
      t.timestamps
    end
    add_index :invitations, :token, unique: true
    add_index :invitations, :email

    create_table :settings do |t|
      t.string :key, null: false
      t.text :value
      t.timestamps
    end
    add_index :settings, :key, unique: true

    # Hearth Auth: emailed sign-in links and codes, and links an admin hands over.
    create_table :sign_in_links do |t|
      t.references :user, null: false, foreign_key: true
      t.string :token_digest, null: false
      t.string :code_digest
      t.integer :code_attempts, null: false, default: 0
      t.datetime :expires_at, null: false
      t.timestamps
    end
    add_index :sign_in_links, :token_digest, unique: true
  end
end
