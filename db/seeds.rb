# Demo data for development only: `bin/rails db:seed` on an empty database
# makes a game master with a game ready to deal. The password is
# "werewolf-dev-123"; sign in as gm@example.test (the admin).
# Production and test stay empty: the setup page makes the first account.
return unless Rails.env.development?
return if User.exists?

gm = User.create!(first_name: "Dana", email: "gm@example.test", password: "werewolf-dev-123",
                  color: "#ec4899", admin: true)
game = gm.games.create!(name: "Friday night", flavor: "werewolf")
%w[Ana Ben Cleo Dev Eli Fay Gus].each { |name| game.players.create!(name: name) }
puts "Seeded: sign in as gm@example.test / werewolf-dev-123. Game code #{game.join_code}."
