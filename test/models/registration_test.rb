require "test_helper"

class RegistrationTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper
  include ActionMailer::TestHelper

  setup do
    @padel = accounts(:padel)
    @owner = users(:padel_owner)
    @luis = users(:padel_customer)
    @sam = users(:padel_shared)
    @gala = users(:padel_incomplete)
    @court_1 = units(:court_1)
    @court_2 = units(:court_2)
  end

  # --- requesting -----------------------------------------------------------------------

  test "a new request is pending and holds no spots" do
    event = published_event([ @court_1, @court_2 ])
    registration = request_spot(event, @luis)

    assert registration.pending?
    in_tenant(@padel) { assert_equal 8, event.spots_left }
  end

  test "a request is for 1 or 2 spots" do
    event = published_event([ @court_1 ])
    in_tenant(@padel) do
      assert Registration.new(event: event, user: @luis, spots: 1).valid?
      assert Registration.new(event: event, user: @luis, spots: 2).valid?
      assert_not Registration.new(event: event, user: @luis, spots: 3).valid?
      assert_not Registration.new(event: event, user: @luis, spots: 0).valid?
    end
  end

  test "one live request per person, but a rejected or cancelled one can be redone" do
    event = published_event([ @court_1 ])
    first = request_spot(event, @luis)
    in_tenant(@padel) { assert_not Registration.new(event: event, user: @luis).valid? }

    in_tenant(@padel) { first.reject!(by: @owner) }
    second = request_spot(event, @luis)
    in_tenant(@padel) { second.cancel! }

    assert request_spot(event, @luis).pending?
  end

  test "requests are refused for drafts, cancelled events, tournaments and finished events" do
    in_tenant(@padel) do
      assert_not Registration.new(event: draft_event([ @court_1 ]), user: @luis).valid?

      cancelled = published_event([ @court_1 ], from: 8, to: 9).tap(&:cancel!)
      assert_not Registration.new(event: cancelled, user: @luis).valid?

      tournament = published_event([ @court_2 ], kind: :tournament)
      assert_not Registration.new(event: tournament, user: @luis).valid?
    end

    event = published_event([ @court_1 ], from: 18, to: 20, day: 20)
    travel_to hour(21, day: 20) do
      in_tenant(@padel) { assert_not Registration.new(event: event, user: @luis).valid? }
    end
  end

  test "requests respect the registration window" do
    opens_later = published_event([ @court_1 ], registration_opens_at: hour(12, day: 11))
    closed = published_event([ @court_2 ], registration_closes_at: hour(10, day: 11))

    travel_to hour(9, day: 11) do
      in_tenant(@padel) do
        assert_not Registration.new(event: opens_later, user: @luis).valid?
        assert Registration.new(event: closed, user: @luis).valid?
      end
    end
    travel_to hour(13, day: 11) do
      in_tenant(@padel) do
        assert Registration.new(event: opens_later, user: @luis).valid?
        assert_not Registration.new(event: closed, user: @luis).valid?
      end
    end
  end

  # --- approving ------------------------------------------------------------------------

  test "approving confirms the request, holds the spots and records who decided" do
    event = published_event([ @court_1 ])
    registration = request_spot(event, @luis, spots: 2)

    assert_enqueued_email_with RegistrationsMailer, :approved, args: [ registration ] do
      in_tenant(@padel) { registration.approve!(by: @owner) }
    end

    registration.reload
    assert registration.confirmed?
    assert_equal @owner.id, registration.decided_by_id
    assert registration.decided_at
    in_tenant(@padel) { assert_equal 2, event.spots_taken }
  end

  test "approving emails the confirmation unless the business turned that off" do
    event = published_event([ @court_1 ], capacity_override: 4)
    first = request_spot(event, @luis)
    second = request_spot(event, @sam)

    assert_enqueued_emails 1 do
      in_tenant(@padel) { first.approve!(by: @owner) }
    end

    @padel.update!(send_approval_emails: false)
    assert_no_enqueued_emails do
      in_tenant(@padel) { second.approve!(by: @owner) }
    end
    assert second.reload.confirmed?, "the spot is still confirmed without the email"
  end

  test "the confirmation email setting is per business and on by default" do
    assert accounts(:padel).send_approval_emails?
    assert accounts(:barber).send_approval_emails?
    accounts(:padel).update!(send_approval_emails: false)
    assert accounts(:barber).reload.send_approval_emails?
  end

  test "approving is refused when there is not enough room, and the request stays pending" do
    event = published_event([ @court_1 ], capacity_override: 3)
    approved_spot(event, @luis, spots: 2)
    too_big = request_spot(event, @sam, spots: 2)
    fits = request_spot(event, @gala, spots: 1)

    in_tenant(@padel) do
      assert_raises(Registration::NotEnoughSpots) { too_big.approve!(by: @owner) }
      assert too_big.reload.pending?

      fits.approve!(by: @owner)
      assert_equal 0, event.spots_left
    end
  end

  test "approving never overbooks: spots are recounted at the moment of approval" do
    event = published_event([ @court_1 ], capacity_override: 2)
    a = request_spot(event, @luis, spots: 2)
    b = request_spot(event, @sam, spots: 2)

    # Both look fine when the admin opens the inbox...
    in_tenant(@padel) { assert_not a.waitlisted? && b.waitlisted? }
    in_tenant(@padel) { a.approve!(by: @owner) }

    # ...but once the first is approved, the second no longer fits.
    stale_b = Registration.unscoped.find(b.id)
    in_tenant(@padel) { assert_raises(Registration::NotEnoughSpots) { stale_b.approve!(by: @owner) } }
    in_tenant(@padel) { assert_equal 2, event.spots_taken }
  end

  test "only pending requests can be approved, and not after the event started" do
    event = published_event([ @court_1 ])
    registration = approved_spot(event, @luis)
    in_tenant(@padel) { assert_raises(Registration::InvalidTransition) { registration.approve!(by: @owner) } }

    late = request_spot(event, @sam)
    travel_to hour(18, 30) do
      in_tenant(@padel) { assert_raises(Registration::InvalidTransition) { late.approve!(by: @owner) } }
    end
  end

  # --- rejecting ------------------------------------------------------------------------

  test "rejecting records the note and tells the player" do
    event = published_event([ @court_1 ])
    registration = request_spot(event, @luis)

    assert_enqueued_email_with RegistrationsMailer, :rejected, args: [ registration ] do
      in_tenant(@padel) { registration.reject!(by: @owner, note: "Level too advanced") }
    end

    registration.reload
    assert registration.rejected?
    assert_equal "Level too advanced", registration.decision_note
    assert_equal @owner.id, registration.decided_by_id
    in_tenant(@padel) { assert_raises(Registration::InvalidTransition) { registration.approve!(by: @owner) } }
  end

  # --- the waitlist ---------------------------------------------------------------------

  test "a pending request is on the waitlist while the event is full for it" do
    event = published_event([ @court_1 ], capacity_override: 2)
    approved_spot(event, @luis, spots: 2)
    waiting = request_spot(event, @sam, spots: 1)

    in_tenant(@padel) { assert waiting.waitlisted? }
  end

  test "a freed spot lets the admin approve the next person in line, never automatically" do
    event = published_event([ @court_1 ], capacity_override: 2)
    holder = approved_spot(event, @luis, spots: 2)
    waiting = request_spot(event, @sam, spots: 1)
    in_tenant(@padel) { assert_raises(Registration::NotEnoughSpots) { waiting.approve!(by: @owner) } }

    in_tenant(@padel) { holder.cancel! }

    assert waiting.reload.pending?, "nothing is approved automatically"
    in_tenant(@padel) do
      assert_not waiting.waitlisted?
      waiting.approve!(by: @owner)
    end
    assert waiting.reload.confirmed?
  end

  test "queue position follows the order of requests" do
    event = published_event([ @court_1 ])
    first = request_spot(event, @luis)
    second = request_spot(event, @sam)
    third = request_spot(event, @gala)

    in_tenant(@padel) { assert_equal [ 1, 2, 3 ], [ first, second, third ].map(&:queue_position) }
    in_tenant(@padel) { first.reject!(by: @owner) }
    in_tenant(@padel) { assert_equal [ nil, 1, 2 ], [ first, second, third ].map { |r| r.reload.queue_position } }
  end

  # --- cancelling -----------------------------------------------------------------------

  test "a player cancelling does not email the club's removal notice; a manager removing a confirmed player does" do
    event = published_event([ @court_1 ])
    withdrawn = approved_spot(event, @luis)
    removed = approved_spot(event, @sam)

    assert_no_enqueued_emails { in_tenant(@padel) { withdrawn.cancel! } }
    assert_enqueued_email_with RegistrationsMailer, :removed_by_club, args: [ removed ] do
      in_tenant(@padel) { removed.cancel!(by: @owner) }
    end
    assert withdrawn.reload.cancelled? && withdrawn.cancelled_at
    in_tenant(@padel) { assert_equal 0, event.spots_taken }
  end

  test "players can withdraw a pending request until the event starts, but never a confirmed spot" do
    event = published_event([ @court_1 ])
    pending = request_spot(event, @luis)
    confirmed = approved_spot(event, @sam)

    travel_to hour(11) do
      in_tenant(@padel) do
        assert pending.cancellable_by_player?
        assert_not confirmed.cancellable_by_player?, "once approved, only the club can remove the spot"
      end
    end
    travel_to hour(17, 59) do
      in_tenant(@padel) { assert pending.cancellable_by_player? }
    end
    travel_to hour(18) do
      in_tenant(@padel) { assert_not pending.cancellable_by_player?, "the event started" }
    end
  end

  test "a request that is rejected or cancelled is not cancellable" do
    event = published_event([ @court_1 ])
    rejected = request_spot(event, @luis)
    in_tenant(@padel) { rejected.reject!(by: @owner) }
    cancelled = request_spot(event, @sam)
    in_tenant(@padel) { cancelled.cancel! }

    in_tenant(@padel) { assert_not rejected.cancellable_by_player? || cancelled.cancellable_by_player? }
  end

  test "only pending and confirmed requests of upcoming events count as upcoming" do
    soon = published_event([ @court_1 ])
    pending = request_spot(soon, @luis)

    in_tenant(@padel) { assert_includes Registration.for_upcoming_events, pending }
    travel_to hour(21) do
      in_tenant(@padel) { assert_not_includes Registration.for_upcoming_events, pending }
    end
  end

  test "cancelling the event cancels pending and confirmed registrations but leaves rejected ones" do
    event = published_event([ @court_1 ])
    pending = request_spot(event, @luis)
    confirmed = approved_spot(event, @sam)
    rejected = request_spot(event, @gala)
    in_tenant(@padel) { rejected.reject!(by: @owner) }

    in_tenant(@padel) { event.cancel! }

    assert_equal %w[ cancelled cancelled rejected ], [ pending, confirmed, rejected ].map { |r| r.reload.status }
  end

  # --- tenant safety ---------------------------------------------------------------------

  test "the database rejects a registration for a user of another business" do
    event = published_event([ @court_1 ])

    assert_raises(ActiveRecord::InvalidForeignKey) do
      Registration.transaction(requires_new: true) do
        ActsAsTenant.without_tenant do
          Registration.insert_all!([ { account_id: @padel.id, event_id: event.id, user_id: users(:barber_owner).id,
                                       status: "pending", spots: 1, created_at: Time.current, updated_at: Time.current } ])
        end
      end
    end
  end
end
