require "test_helper"

class Admin::RegistrationsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @padel = accounts(:padel)
    @owner = users(:padel_owner)
    @luis = users(:padel_customer)
    @event = published_event([ units(:court_1) ], title: "Friday open play", capacity_override: 2)
    use_tenant(@padel)
  end

  def status_of(registration)
    Registration.unscoped.find(registration.id).status
  end

  # --- access ---------------------------------------------------------------------------

  test "anonymous visitors are sent to sign in" do
    get admin_registrations_path
    assert_redirected_to new_session_path
  end

  test "customers are turned away from the inbox and cannot approve" do
    registration = request_spot(@event, @luis)
    sign_in_via_form(users(:padel_shared))

    get admin_registrations_path
    assert_redirected_to root_path

    post approve_admin_registration_path(registration)
    assert_redirected_to root_path
    assert_equal "pending", status_of(registration)

    post reject_admin_registration_path(registration)
    assert_equal "pending", status_of(registration)
  end

  # --- what the admin sees --------------------------------------------------------------

  test "the inbox shows who asked, their data, and for which event" do
    request_spot(@event, @luis, spots: 2)
    sign_in_via_form(@owner)

    get admin_registrations_path

    assert_response :success
    assert_select "h2", /Friday open play/
    assert_select "li" do
      assert_select "p", "Luis Player"
      assert_select "a[href=?]", "mailto:luis@example.com"
      assert_select "a[href=?]", "tel:+51999000002"
      assert_select "dd", "10000002"
    end
    assert_select "li", /2 lugares/
    assert_select "li", /en cola: #1/
    assert_select "header", /Confirmados: 0 de 2/
  end

  test "requests are listed per event in the order they came in" do
    request_spot(@event, @luis)
    request_spot(@event, users(:padel_shared))
    sign_in_via_form(@owner)

    get admin_registrations_path

    names = css_select("li p.font-semibold").map(&:text)
    assert_equal [ "Luis Player", "Sam Shared" ], names
  end

  test "only this business's requests are visible" do
    request_spot(@event, @luis)
    foreign_event = published_event([ units(:chair_1) ], account: accounts(:barber), title: "Barber night")
    foreign = request_spot(foreign_event, users(:barber_shared))
    sign_in_via_form(@owner)

    get admin_registrations_path

    assert_select "h2", { text: /Barber night/, count: 0 }
    assert_select "p", { text: "Sam Shared", count: 0 }
    assert_select "li", count: 1
    assert foreign
  end

  test "tabs separate pending, approved and closed requests" do
    approved_spot(@event, @luis)
    pending = request_spot(@event, users(:padel_shared))
    sign_in_via_form(@owner)

    get admin_registrations_path
    assert_select "li", count: 1
    assert_select "li", /Sam Shared/

    get admin_registrations_path(tab: "confirmed")
    assert_select "li", count: 1
    assert_select "li", /Luis Player/

    in_tenant(@padel) { pending.reject!(by: @owner, note: "Full of beginners") }
    get admin_registrations_path(tab: "closed")
    assert_select "li", /Sam Shared/
    assert_select "li", /Full of beginners/
  end

  test "approving is disabled when the event has no room for the request" do
    approved_spot(@event, @luis, spots: 2)
    request_spot(@event, users(:padel_shared))
    sign_in_via_form(@owner)

    get admin_registrations_path

    assert_select "button[disabled]", text: "Aprobar"
    assert_select "li", /Sin cupo: quedan 0, pide 1/
  end

  test "the nav badge counts pending requests for managers only" do
    request_spot(@event, @luis)
    request_spot(@event, users(:padel_shared))

    sign_in_via_form(@owner)
    get root_path
    assert_select "nav a[href=?] span", admin_registrations_path, text: "2"

    delete session_path
    sign_in_via_form(users(:padel_customer))
    get root_path
    assert_select "nav a[href=?]", admin_registrations_path, count: 0
  end

  # --- approving ------------------------------------------------------------------------

  test "approving confirms the request, records the admin, and emails the player" do
    registration = request_spot(@event, @luis)
    sign_in_via_form(@owner)

    assert_enqueued_email_with RegistrationsMailer, :approved, args: [ registration ] do
      post approve_admin_registration_path(registration)
    end

    assert_redirected_to admin_registrations_path
    stored = Registration.unscoped.find(registration.id)
    assert stored.confirmed?
    assert_equal @owner.id, stored.decided_by_id
    follow_redirect!
    assert_select "#notice", /Aprobaste a Luis Player/
  end

  test "approving without enough room is refused and nothing changes" do
    approved_spot(@event, users(:padel_shared), spots: 2)
    registration = request_spot(@event, @luis)
    sign_in_via_form(@owner)

    assert_no_enqueued_emails do
      post approve_admin_registration_path(registration)
    end

    assert_redirected_to admin_registrations_path
    follow_redirect!
    assert_select "#alert", /No hay lugares suficientes/
    assert_equal "pending", status_of(registration)
  end

  test "nothing is approved unless a manager does it" do
    request_spot(@event, @luis)
    request_spot(@event, users(:padel_shared))
    sign_in_via_form(@owner)
    get admin_registrations_path

    assert_equal [ "pending", "pending" ], Registration.unscoped.pluck(:status)
    in_tenant(@padel) { assert_equal 2, @event.spots_left }
  end

  test "a registration of another business cannot be approved" do
    foreign_event = published_event([ units(:chair_1) ], account: accounts(:barber))
    foreign = request_spot(foreign_event, users(:barber_shared))
    sign_in_via_form(@owner)

    post approve_admin_registration_path(foreign)

    assert_response :not_found
    assert_equal "pending", status_of(foreign)
  end

  # --- rejecting and removing -----------------------------------------------------------

  test "rejecting stores the note, and emails the player" do
    registration = request_spot(@event, @luis)
    sign_in_via_form(@owner)

    assert_enqueued_email_with RegistrationsMailer, :rejected, args: [ registration ] do
      post reject_admin_registration_path(registration), params: { note: "Level too high" }
    end

    stored = Registration.unscoped.find(registration.id)
    assert stored.rejected?
    assert_equal "Level too high", stored.decision_note
    assert_equal @owner.id, stored.decided_by_id
  end

  test "an admin can remove a confirmed player, freeing the spot" do
    registration = approved_spot(@event, @luis, spots: 2)
    sign_in_via_form(@owner)

    assert_enqueued_email_with RegistrationsMailer, :removed_by_club, args: [ registration ] do
      post cancel_admin_registration_path(registration)
    end

    assert_equal "cancelled", status_of(registration)
    in_tenant(@padel) { assert_equal 2, @event.spots_left }
  end

  test "a decided request cannot be approved or rejected again" do
    registration = approved_spot(@event, @luis)
    sign_in_via_form(@owner)

    post approve_admin_registration_path(registration)
    assert_redirected_to admin_registrations_path
    post reject_admin_registration_path(registration)
    assert_equal "confirmed", status_of(registration)
  end


  # --- the counters ------------------------------------------------------------------------

  test "the tab counters and the nav badge drop requests once they are decided" do
    a = request_spot(@event, @luis)
    b = request_spot(@event, users(:padel_shared))
    sign_in_via_form(@owner)

    get admin_registrations_path
    assert_select "nav[aria-label] a[aria-current=page]", /Pendientes\s*2/
    assert_select "header nav a[href=?] span", admin_registrations_path, text: "2"

    in_tenant(@padel) { [ a, b ].each { |registration| registration.approve!(by: @owner) } }

    get admin_registrations_path
    assert_select "a[aria-current=page]", /Pendientes\s*0/
    assert_select "header nav a[href=?] span", admin_registrations_path, count: 0
    assert_select "a", text: /Aprobadas\s*2/
  end

  test "requests for finished events are not counted anywhere, matching what the list shows" do
    stale = request_spot(@event, @luis)
    sign_in_via_form(@owner)

    travel_to hour(21) do
      get admin_registrations_path
      assert_select "a[aria-current=page]", /Pendientes\s*0/
      assert_select "li", count: 0
      assert_select "header nav a[href=?] span", admin_registrations_path, count: 0
    end
    assert stale.reload.pending?
  end

  # --- roles -------------------------------------------------------------------------------

  test "operators can work the inbox: see, approve and reject" do
    a = request_spot(@event, @luis)
    b = request_spot(@event, users(:padel_shared))
    sign_in_via_form(users(:padel_operator))

    get admin_registrations_path
    assert_response :success

    post approve_admin_registration_path(a)
    post reject_admin_registration_path(b)
    assert_equal "confirmed", status_of(a)
    assert_equal "rejected", status_of(b)
    assert_equal users(:padel_operator).id, Registration.unscoped.find(a.id).decided_by_id
  end

  test "admins can work the inbox too" do
    a = request_spot(@event, @luis)
    sign_in_via_form(users(:padel_admin))
    post approve_admin_registration_path(a)
    assert_equal "confirmed", status_of(a)
  end
end
