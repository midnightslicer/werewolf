module ApplicationCable
  # Websocket connection for Turbo Stream broadcasts. The TV screen and the
  # players' phones have no account, so connections are anonymous: what a
  # page may hear is decided by its stream's signed name alone. A player's
  # card stream names the phone's claim on the seat (Player#card_stream), so
  # a phone that loses its seat stops hearing it.
  class Connection < ActionCable::Connection::Base
  end
end
