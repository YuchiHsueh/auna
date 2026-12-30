require "test_helper"

class EventsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @padel = accounts(:padel)
    use_tenant(@padel)
  end

  test "the list is public and shows only this business's published, upcoming events" do
    published_event([ units(:court_1) ], title: "Friday open play")
    draft_event([ units(:court_2) ], title: "Secret draft")
    published_event([ units(:tennis_1) ], title: "Cancelled night", from: 8, to: 9).tap { |event| in_tenant(@padel) { event.cancel! } }
    published_event([ units(:chair_1) ], title: "Barber event", account: accounts(:barber))

    get events_path

    assert_response :success
    assert_select "h2", "Friday open play"
    assert_select "h2", { text: "Secret draft", count: 0 }
    assert_select "h2", { text: "Cancelled night", count: 0 }
    assert_select "h2", { text: "Barber event", count: 0 }
  end

  test "the list shows open spots and flags a full event" do
    open_event = published_event([ units(:court_1) ], title: "Open", capacity_override: 4)
    full_event = published_event([ units(:court_2) ], title: "Full", capacity_override: 1, from: 20, to: 21)
    approved_spot(full_event, users(:padel_customer))

    get events_path

    assert_select "li", text: /Open.*4 lugares disponibles/m
    assert_select "li", text: /Full.*Completo/m
  end

  test "an event page is public and invites visitors to sign in" do
    event = published_event([ units(:court_1) ])
    get event_path(event)

    assert_response :success
    assert_select "a[href=?]", new_session_path
    assert_select "form[action=?]", event_reservation_path(event), count: 0
  end

  test "a signed-in player sees the request form, and that approval is needed" do
    event = published_event([ units(:court_1) ])
    sign_in_via_form(users(:padel_customer))

    get event_path(event)

    assert_select "form[action=?]", event_reservation_path(event) do
      assert_select "select[name=?] option", "reservation[spots]", count: 2
      assert_select "input[type=submit][value=?]", "Solicitar lugar"
    end
    assert_select "aside", /no queda reservado hasta que el club apruebe/
  end

  test "on a full event the form offers the waitlist" do
    event = published_event([ units(:court_1) ], capacity_override: 1)
    approved_spot(event, users(:padel_shared))
    sign_in_via_form(users(:padel_customer))

    get event_path(event)

    assert_select "input[type=submit][value=?]", "Unirme a la lista de espera"
  end

  test "a player with a pending request sees its status and can cancel" do
    event = published_event([ units(:court_1) ])
    request_spot(event, users(:padel_customer), spots: 2)
    sign_in_via_form(users(:padel_customer))

    get event_path(event)

    assert_select "aside", /Pendiente de aprobación/
    assert_select "aside", /2 lugares/
    assert_select "form[action=?] input[name=_method][value=delete]", event_reservation_path(event)
    assert_select "button", text: "Cancelar mi solicitud"
  end

  test "a waitlisted player sees their position" do
    event = published_event([ units(:court_1) ], capacity_override: 1)
    approved_spot(event, users(:padel_shared))
    request_spot(event, users(:padel_customer))
    sign_in_via_form(users(:padel_customer))

    get event_path(event)

    assert_select "aside", /En lista de espera/
    assert_select "aside", /posición 1/
  end

  test "tournaments do not take individual reservations yet" do
    event = published_event([ units(:court_1) ], kind: :tournament)
    sign_in_via_form(users(:padel_customer))

    get event_path(event)

    assert_select "form[action=?]", event_reservation_path(event), count: 0
    assert_select "aside", /torneos/
  end

  test "drafts, cancelled events and other businesses' events are not found" do
    draft = draft_event([ units(:court_1) ])
    foreign = published_event([ units(:chair_1) ], account: accounts(:barber))

    get event_path(draft)
    assert_response :not_found
    get event_path(foreign)
    assert_response :not_found
  end


  # --- the confirmed list ------------------------------------------------------------------

  test "anyone, even signed out, sees who is confirmed, by first name and last initial" do
    event = published_event([ units(:court_1) ], capacity_override: 6)
    approved_spot(event, users(:padel_customer), spots: 2)
    approved_spot(event, users(:padel_shared))
    request_spot(event, users(:padel_incomplete)) # pending: not listed

    get event_path(event)

    assert_select "h2", /Jugadores confirmados \(3\)/
    assert_select "li", text: /Luis P\./
    assert_select "li", text: /Sam S\./
    assert_select "li", text: /2 lugares/
    assert_select "li", text: /Gala/, count: 0
  end

  test "the confirmed list shows only public data and no rejected or cancelled players" do
    event = published_event([ units(:court_1) ])
    approved_spot(event, users(:padel_customer))
    rejected = request_spot(event, users(:padel_shared))
    in_tenant(@padel) { rejected.reject!(by: users(:padel_owner)) }

    get event_path(event)

    assert_no_match(/Player\b|luis@example|\+51999000002|10000002|Shared/, response.body.gsub(/Luis P\./, ""))
    assert_select "li", text: /Sam/, count: 0
  end

  test "an event with nobody confirmed says so" do
    get event_path(published_event([ units(:court_1) ]))
    assert_select "p", /Todavía no hay jugadores confirmados/
  end
end
