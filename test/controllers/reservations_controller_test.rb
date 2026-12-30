require "test_helper"

class ReservationsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @padel = accounts(:padel)
    @luis = users(:padel_customer)
    @event = published_event([ units(:court_1), units(:court_2) ])
    use_tenant(@padel)
  end

  def registrations_for(user)
    Registration.unscoped.where(user_id: user.id)
  end

  test "requesting needs a signed-in user" do
    post event_reservation_path(@event), params: { reservation: { spots: 1 } }
    assert_redirected_to new_session_path
    assert_equal 0, Registration.unscoped.count
  end

  test "requesting creates a pending request that holds nothing, and emails the player" do
    sign_in_via_form(@luis)

    assert_enqueued_email_with RegistrationsMailer, :requested, args: ->(args) { args.first.is_a?(Registration) } do
      post event_reservation_path(@event), params: { reservation: { spots: 2 } }
    end

    assert_redirected_to event_path(@event)
    follow_redirect!
    assert_select "#notice", /El club la revisará/
    registration = registrations_for(@luis).sole
    assert registration.pending?
    assert_equal 2, registration.spots
    in_tenant(@padel) { assert_equal 8, @event.spots_left, "a request must not hold spots" }
  end

  test "spots default to one" do
    sign_in_via_form(@luis)
    post event_reservation_path(@event)
    assert_equal 1, registrations_for(@luis).sole.spots
  end

  test "asking for more than the maximum is refused" do
    sign_in_via_form(@luis)

    post event_reservation_path(@event), params: { reservation: { spots: 3 } }

    assert_redirected_to event_path(@event)
    assert_equal 0, registrations_for(@luis).count
  end

  test "a second request for the same event is refused" do
    sign_in_via_form(@luis)
    post event_reservation_path(@event), params: { reservation: { spots: 1 } }

    post event_reservation_path(@event), params: { reservation: { spots: 1 } }

    assert_redirected_to event_path(@event)
    assert_equal 1, registrations_for(@luis).count
  end

  test "a full event still takes a request: it goes on the waitlist" do
    full = published_event([ units(:tennis_1) ], capacity_override: 1, from: 9, to: 10)
    approved_spot(full, users(:padel_shared))
    sign_in_via_form(@luis)

    post event_reservation_path(full), params: { reservation: { spots: 1 } }

    registration = registrations_for(@luis).sole
    assert registration.pending?
    in_tenant(@padel) { assert registration.waitlisted? }
  end

  test "requests are refused outside the registration window" do
    closed = published_event([ units(:tennis_1) ], from: 9, to: 10, registration_closes_at: hour(8, day: 11))
    sign_in_via_form(@luis)

    travel_to hour(9, day: 11) do
      post event_reservation_path(closed), params: { reservation: { spots: 1 } }
    end

    assert_redirected_to event_path(closed)
    assert_equal 0, registrations_for(@luis).count
  end

  test "drafts and other businesses' events cannot be requested" do
    draft = draft_event([ units(:tennis_1) ], from: 9, to: 10)
    foreign = published_event([ units(:chair_1) ], account: accounts(:barber))
    sign_in_via_form(@luis)

    post event_reservation_path(draft), params: { reservation: { spots: 1 } }
    assert_response :not_found
    post event_reservation_path(foreign), params: { reservation: { spots: 1 } }
    assert_response :not_found
    assert_equal 0, registrations_for(@luis).count
  end

  test "a player cancels their own request" do
    request_spot(@event, @luis)
    sign_in_via_form(@luis)

    delete event_reservation_path(@event)

    assert_redirected_to reservations_path
    assert registrations_for(@luis).sole.cancelled?
  end

  test "a confirmed spot cannot be cancelled by the player, even by calling the endpoint" do
    registration = approved_spot(@event, @luis)
    sign_in_via_form(@luis)

    delete event_reservation_path(@event)

    assert_redirected_to event_path(@event)
    follow_redirect!
    assert_select "#alert", /ya no se puede cancelar/
    assert Registration.unscoped.find(registration.id).confirmed?
  end

  test "a pending request cannot be cancelled once the event started" do
    registration = request_spot(@event, @luis)
    sign_in_via_form(@luis)

    travel_to(hour(19)) { delete event_reservation_path(@event) }

    assert Registration.unscoped.find(registration.id).pending?
  end

  test "no cancel button once the event has started, even for a pending request" do
    request_spot(@event, @luis)
    sign_in_via_form(@luis)

    travel_to(hour(19)) do
      get event_path(@event)
      assert_select "button", text: /Cancelar/, count: 0
    end
  end

  test "the cancel button shows for a pending request and not for a confirmed spot" do
    pending = request_spot(@event, @luis)
    sign_in_via_form(@luis)

    get event_path(@event)
    assert_select "form[action=?] button, form[action=?] input[type=submit]", event_reservation_path(@event), event_reservation_path(@event), text: /Cancelar/
    get reservations_path
    assert_select "button", text: "Cancelar"

    in_tenant(@padel) { pending.approve!(by: users(:padel_owner)) }

    get event_path(@event)
    assert_select "button", text: /Cancelar/, count: 0
    assert_select "p", /comunícate con el club/
    get reservations_path
    assert_select "button", text: "Cancelar", count: 0
  end

  test "a player cannot cancel someone else's registration" do
    other = request_spot(@event, users(:padel_shared))
    sign_in_via_form(@luis)

    delete event_reservation_path(@event)

    assert_response :not_found
    assert Registration.unscoped.find(other.id).pending?
  end

  test "my reservations lists only my own, with their state" do
    mine = request_spot(@event, @luis, spots: 2)
    request_spot(@event, users(:padel_shared))
    approved_event = published_event([ units(:tennis_1) ], from: 9, to: 10)
    approved_spot(approved_event, @luis)
    sign_in_via_form(@luis)

    get reservations_path

    assert_response :success
    assert_select "li", count: 2
    assert_select "li", /Pendiente de aprobación/
    assert_select "li", /Confirmada/
    assert_select "li", /2 lugares/
    assert_select "li", { text: /Sam Shared/, count: 0 }
    assert mine
  end

  test "a rejection note is shown to the player" do
    registration = request_spot(@event, @luis)
    in_tenant(@padel) { registration.reject!(by: users(:padel_owner), note: "Solo nivel avanzado") }
    sign_in_via_form(@luis)

    get reservations_path

    assert_select "li", /No aprobada/
    assert_select "li", /Solo nivel avanzado/
  end

  test "my reservations needs a signed-in user" do
    get reservations_path
    assert_redirected_to new_session_path
  end
end
