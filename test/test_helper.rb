ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require "hearth_auth/test_helpers"

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    fixtures :all
  end
end

# Requests made by integration tests share the test's thread, so Current (the
# per-request cache of settings, user and space) would leak from one
# request into the next and into the test's own assertions.
module ResetCurrentAfterRequest
  def process(...)
    super(...)
  ensure
    Current.reset
  end
end
ActionDispatch::Integration::Session.prepend(ResetCurrentAfterRequest)

class ActionDispatch::IntegrationTest
  include Devise::Test::IntegrationHelpers
  include HearthAuth::Test::IntegrationHelpers # new_authenticator, register_passkey, sign_in_with_passkey
  include ActionView::RecordIdentifier

  # The CSS selector for a wish's card.
  def wish_card(wish) = "##{dom_id(wish)}"
end

FakeAuthenticator = HearthAuth::Test::FakeAuthenticator
