ENV["RAILS_ENV"] ||= "test"
require_relative "../config/environment"
require "rails/test_help"
require_relative "test_helpers/session_test_helper"

# Stands in for Google so tests never touch the network.
class FakeGoogle
  attr_accessor :profile, :fail

  def initialize(profile = nil)
    @profile = profile
  end

  def enabled? = true

  def authorization_url(state:)
    "https://accounts.google.com/o/oauth2/v2/auth?state=#{CGI.escape(state)}"
  end

  def profile_for(code:)
    raise GoogleOauth::Error, "boom" if fail
    profile
  end
end

module ActiveSupport
  class TestCase
    # Run tests in parallel with specified workers
    parallelize(workers: :number_of_processors)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    PASSWORD = "password123".freeze

    # Run a block as one business, the way a request would.
    def in_tenant(account, &block)
      ActsAsTenant.with_tenant(account, &block)
    end

    # A wall-clock time in a business's own time zone on a fixed future day, so tests
    # don't depend on when they run. hour(18) is 18:00 on 2027-01-12 at the padel club.
    def hour(hour, minute = 0, day: 12, account: accounts(:padel))
      Time.find_zone!(account.time_zone).local(2027, 1, day, hour, minute)
    end

    # A draft event at the padel club with the given units planned for its whole window.
    def draft_event(units = [], from: 18, to: 20, day: 12, kind: :open_play, account: accounts(:padel), **attrs)
      location = account == accounts(:barber) ? locations(:barber_main) : locations(:padel_main)
      in_tenant(account) do
        event = Event.create!({ location: location, title: "Event #{from}-#{to}", kind: kind,
                                starts_at: hour(from, day: day, account: account), ends_at: hour(to, day: day, account: account) }.merge(attrs))
        event.plan_units!(units) if units.any?
        event
      end
    end

    def published_event(units, **opts)
      draft_event(units, **opts).tap { |event| in_tenant(event.account) { event.publish! } }
    end

    # A player's request for a spot (pending: holds nothing yet).
    def request_spot(event, user, spots: 1)
      in_tenant(event.account) { Registration.create!(event: event, user: user, spots: spots) }
    end

    # A request that a manager has approved.
    def approved_spot(event, user, spots: 1, by: users(:padel_owner))
      request_spot(event, user, spots: spots).tap { |registration| in_tenant(event.account) { registration.approve!(by: by) } }
    end

    # Never let a tenant leak from one test into the next.
    teardown do
      ActsAsTenant.current_tenant = nil
      Current.reset
      GoogleOauth.current = nil
    end

    def google_profile(**overrides)
      GoogleOauth::Profile.new(**{ uid: "g-123", email: "nora@gmail.com", email_verified: true,
                                   first_name: "Nora", last_name: "Gomez" }.merge(overrides))
    end
  end
end

class ActionDispatch::IntegrationTest
  # Each business lives on its own subdomain.
  def use_tenant(account)
    host! "#{account.subdomain}.localhost"
  end

  def sign_in_via_form(user, password: PASSWORD)
    use_tenant(user.account)
    post session_path, params: { email_address: user.email_address, password: password }
  end
end
