require "test_helper"

class EventTest < ActiveSupport::TestCase
  setup do
    @padel = accounts(:padel)
    @court_1 = units(:court_1)
    @court_2 = units(:court_2)
  end

  test "capacity is derived from the units the event holds" do
    event = draft_event([ @court_1, @court_2 ])
    assert_equal 8, in_tenant(@padel) { event.capacity }
  end

  test "capacity override wins" do
    event = draft_event([ @court_1, @court_2 ], capacity_override: 6)
    assert_equal 6, in_tenant(@padel) { event.capacity }
  end

  test "a unit used in two windows counts once toward capacity" do
    event = draft_event([], from: 9, to: 21, kind: :tournament)
    in_tenant(@padel) do
      event.plan_unit!(@court_1, starts_at: hour(9), ends_at: hour(12))
      event.plan_unit!(@court_1, starts_at: hour(15), ends_at: hour(18))
      assert_equal 4, event.capacity
    end
  end

  test "drafts lock nothing, so several drafts can plan the same court" do
    draft_event([ @court_1 ])
    assert draft_event([ @court_1 ]).persisted?
    assert_equal 0, in_tenant(@padel) { Allocation.locked.count }
  end

  test "publishing locks every planned unit and publishes the event" do
    event = published_event([ @court_1, @court_2 ])

    in_tenant(@padel) do
      assert event.reload.published?
      assert event.published_at
      assert_equal 2, event.allocations.locked.count
      assert_equal 0, event.allocations.planned.count
    end
  end

  test "publishing fails when a unit is taken, and the event stays an untouched draft" do
    first = published_event([ @court_1 ])
    second = draft_event([ @court_1, @court_2 ], from: 19, to: 21)

    error = assert_raises(Event::UnitUnavailable) { in_tenant(@padel) { second.publish! } }

    assert_equal in_tenant(@padel) { first.allocations.pluck(:id) }, error.conflicts.map(&:id)
    in_tenant(@padel) do
      assert second.reload.draft?
      assert_equal 0, second.allocations.locked.count, "no partial locks: court 2 must not stay locked"
      assert_equal 2, second.allocations.planned.count
    end
  end

  test "a unit locked by maintenance or a rental blocks an event" do
    in_tenant(@padel) do
      Allocation.create!(unit: @court_1, kind: :maintenance, state: :locked, starts_at: hour(18), ends_at: hour(19))
      Allocation.create!(unit: @court_2, kind: :rental, user: users(:padel_customer), state: :locked, starts_at: hour(19), ends_at: hour(20))
    end

    assert_raises(Event::UnitUnavailable) { in_tenant(@padel) { draft_event([ @court_1 ]).publish! } }
    assert_raises(Event::UnitUnavailable) { in_tenant(@padel) { draft_event([ @court_2 ]).publish! } }
  end

  test "back-to-back events on the same court are fine" do
    published_event([ @court_1 ], from: 18, to: 19)
    assert published_event([ @court_1 ], from: 19, to: 20).published?
  end

  test "different courts at the same time are fine" do
    published_event([ @court_1 ])
    assert published_event([ @court_2 ]).published?
  end

  test "a tournament can hold different units for different windows" do
    tournament = draft_event([], from: 9, to: 21, kind: :tournament, title: "Spring Cup")
    in_tenant(@padel) do
      tournament.plan_unit!(@court_1, starts_at: hour(9), ends_at: hour(21))
      tournament.plan_unit!(@court_2, starts_at: hour(14), ends_at: hour(21))
      tournament.publish!
    end

    # Court 2 is free in the morning, even though the tournament holds it in the afternoon.
    assert published_event([ @court_2 ], from: 9, to: 12).published?
    assert_raises(Event::UnitUnavailable) { in_tenant(@padel) { draft_event([ @court_2 ], from: 13, to: 15).publish! } }
  end

  test "publishing without planned units is rejected" do
    assert_raises(Event::NothingToPublish) { in_tenant(@padel) { draft_event.publish! } }
  end

  test "only drafts can be published or re-planned" do
    event = published_event([ @court_1 ])
    in_tenant(@padel) do
      assert_raises(Event::InvalidTransition) { event.publish! }
      assert_raises(Event::InvalidTransition) { event.plan_units!([ @court_2 ]) }
    end
  end

  test "cancelling frees the units immediately and cancels registrations" do
    event = published_event([ @court_1 ])
    in_tenant(@padel) do
      Registration.create!(event: event, user: users(:padel_customer))
      Registration.create!(event: event, user: users(:padel_shared)).approve!(by: users(:padel_owner))
      event.cancel!

      assert event.reload.cancelled?
      assert event.cancelled_at
      assert_equal 0, event.allocations.count
      assert event.registrations.all?(&:cancelled?)
    end

    assert published_event([ @court_1 ]).published?
  end

  test "a published event's schedule is frozen" do
    event = published_event([ @court_1 ])
    in_tenant(@padel) do
      assert_not event.update(starts_at: hour(19), ends_at: hour(21))
      assert event.errors.key?(:starts_at)
      assert event.reload.update(title: "New title")
    end
  end

  test "a draft's schedule can change" do
    event = draft_event([ @court_1 ])
    in_tenant(@padel) { assert event.update(starts_at: hour(19), ends_at: hour(21)) }
  end

  test "ends_at must be after starts_at" do
    in_tenant(@padel) do
      event = Event.new(location: locations(:padel_main), title: "Bad", starts_at: hour(20), ends_at: hour(18))
      assert_not event.valid?
    end
  end

  test "registration deadlines must be before the event starts" do
    in_tenant(@padel) do
      event = Event.new(location: locations(:padel_main), title: "Bad", starts_at: hour(18), ends_at: hour(20),
                        registration_closes_at: hour(19), cancel_until: hour(19))
      assert_not event.valid?
      assert event.errors.key?(:registration_closes_at)
      assert event.errors.key?(:cancel_until)
    end
  end

  test "only approved registrations hold spots; pending, rejected and cancelled do not" do
    event = published_event([ @court_1 ], capacity_override: 4)

    approved_spot(event, users(:padel_customer), spots: 2)
    request_spot(event, users(:padel_owner), spots: 2)
    gone = approved_spot(event, users(:padel_shared))
    in_tenant(@padel) { gone.cancel! }
    turned_down = request_spot(event, users(:padel_incomplete))
    in_tenant(@padel) { turned_down.reject!(by: users(:padel_owner)) }

    in_tenant(@padel) do
      assert_equal 2, event.spots_taken
      assert_equal 2, event.spots_left
    end
  end

  test "a person can hold only one live registration per event" do
    event = published_event([ @court_1 ])
    request_spot(event, users(:padel_customer))

    in_tenant(@padel) do
      assert_not Registration.new(event: event, user: users(:padel_customer)).valid?

      assert_raises(ActiveRecord::RecordNotUnique) do
        Registration.transaction(requires_new: true) do
          Registration.new(event: event, user: users(:padel_customer)).save!(validate: false)
        end
      end
    end
  end

  test "an event only accepts requests while published, upcoming and registrable" do
    in_tenant(@padel) do
      assert_not draft_event([ @court_1 ]).accepting_registrations?
      assert published_event([ @court_1 ]).accepting_registrations?
      assert_not published_event([ @court_2 ], kind: :tournament).accepting_registrations?
    end
  end

  test "to_ics describes the event for a calendar invite, escaping special characters" do
    event = published_event([ @court_1 ], title: "Open play, level 3; bring balls")

    ics = in_tenant(@padel) { event.to_ics }

    assert_match(/\ABEGIN:VCALENDAR\r\n/, ics)
    assert_includes ics, "DTSTART:20270113T000000Z" # 18:00 in Mexico City is 00:00 UTC the next day
    assert_includes ics, "DTEND:20270113T020000Z"
    assert_includes ics, "SUMMARY:Open play" + 92.chr + ", level 3" + 92.chr + "; bring balls"
    assert_includes ics, "LOCATION:Sede Central"
    assert ics.end_with?("END:VCALENDAR\r\n")
  end

  test "an event cannot use another business's location" do
    in_tenant(@padel) do
      event = Event.new(location: locations(:barber_main), title: "Sneaky", starts_at: hour(18), ends_at: hour(19))
      assert_raises(ActiveRecord::RecordInvalid, ActiveRecord::InvalidForeignKey) do
        Event.transaction(requires_new: true) { event.save! }
      end
    end
  end
end
