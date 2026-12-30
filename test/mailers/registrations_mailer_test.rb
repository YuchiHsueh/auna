require "test_helper"

class RegistrationsMailerTest < ActionMailer::TestCase
  setup do
    @padel = accounts(:padel)
    @event = published_event([ units(:court_1) ], title: "Friday open play", capacity_override: 1)
    @luis = users(:padel_customer)
  end

  def deliver(kind, registration)
    RegistrationsMailer.public_send(kind, registration).message
  end

  test "requested explains the spot is not held until a manager approves" do
    mail = deliver(:requested, request_spot(@event, @luis))

    assert_equal [ "luis@example.com" ], mail.to
    assert_equal "Recibimos tu solicitud para Friday open play", mail.subject
    assert_match(/tu lugar no está reservado/, mail.text_part.body.to_s)
    assert_match %r{http://padelclub\.localhost/reservations}, mail.html_part.body.to_s
  end

  test "requested mentions the waitlist when the event is full" do
    approved_spot(@event, users(:padel_shared))
    mail = deliver(:requested, request_spot(@event, @luis))

    assert_match(/lista de espera/, mail.text_part.body.to_s)
  end

  test "approved attaches a calendar invite and shows the time in the business's time zone" do
    registration = approved_spot(@event, @luis)
    mail = deliver(:approved, registration)

    assert_equal "Tu lugar en Friday open play está confirmado", mail.subject
    attachment = mail.attachments.first
    assert_match(/\.ics\z/, attachment.filename)
    assert_equal "text/calendar", attachment.mime_type
    assert_includes attachment.body.to_s, "DTSTART:20270113T000000Z"
    assert_match(/18:00–20:00/, mail.html_part.body.to_s)
    assert_match(/Sede Central/, mail.text_part.body.to_s)
  end

  test "rejected includes the club's note when there is one" do
    registration = request_spot(@event, @luis)
    in_tenant(@padel) { registration.reject!(by: users(:padel_owner), note: "Solo nivel avanzado") }
    mail = deliver(:rejected, registration)

    assert_match(/Solo nivel avanzado/, mail.text_part.body.to_s)
  end

  test "removed_by_club tells the player their booking was cancelled" do
    mail = deliver(:removed_by_club, approved_spot(@event, @luis))

    assert_equal "Tu reserva en Friday open play fue cancelada", mail.subject
  end

  test "event_cancelled tells the player the whole event was cancelled" do
    mail = deliver(:event_cancelled, approved_spot(@event, @luis))

    assert_equal "Se canceló Friday open play", mail.subject
    assert_match(/el club canceló Friday open play/i, mail.text_part.body.to_s)
  end

  test "emails are written in the business's language and link to its own subdomain" do
    event = published_event([ units(:chair_1) ], title: "Cut night", account: accounts(:barber))
    registration = request_spot(event, users(:barber_owner))
    mail = RegistrationsMailer.requested(registration).message

    assert_equal "We received your request for Cut night", mail.subject
    assert_match %r{http://barbershop\.localhost/reservations}, mail.html_part.body.to_s
    assert_no_match(/padelclub/, mail.html_part.body.to_s)
  end

  test "deliver_later carries the tenant into the background job" do
    registration = request_spot(@event, @luis)

    assert_emails 1 do
      perform_enqueued_jobs do
        in_tenant(@padel) { RegistrationsMailer.requested(registration).deliver_later }
      end
    end
  end


  test "approved lists every detail of the event and of the reservation" do
    event = published_event([ units(:court_1), units(:court_2) ], title: "Sunday americano", kind: :special_class, day: 14,
                            description: "Bring water.\nLevel 3+", host: users(:padel_owner), capacity_override: 8)
    registration = request_spot(event, @luis, spots: 2)
    in_tenant(@padel) { registration.approve!(by: users(:padel_owner)) }
    mail = deliver(:approved, registration.reload)

    [ mail.html_part.body.to_s, mail.text_part.body.to_s ].each do |body|
      assert_includes body, "Sunday americano"
      assert_includes body, "Clase especial"
      assert_includes body, "18:00–20:00"
      assert_includes body, "Sede Central"
      assert_includes body, "Court 1 y Court 2"
      assert_includes body, "Ana Owner" # host
      assert_includes body, "Bring water."
      assert_includes body, registration.reference
      assert_includes body, "Luis Player"
      assert_includes body, "Confirmada"
      assert_match(/2\b/, body)
      assert_match(/solo la puede cancelar el club/, body)
      assert_includes body, "http://padelclub.localhost/reservations"
    end
  end

  test "approved leaves out the optional rows when the event has no host or description" do
    mail = deliver(:approved, approved_spot(@event, @luis))
    text = mail.text_part.body.to_s

    assert_no_match(/Anfitrión|Descripción/, text)
    assert_match(/Unidades: Court 1/, text)
  end

  test "approved is written in the business's language" do
    event = published_event([ units(:chair_1) ], title: "Cut night", account: accounts(:barber))
    registration = request_spot(event, users(:barber_shared))
    in_tenant(accounts(:barber)) { registration.approve!(by: users(:barber_owner)) }
    mail = deliver(:approved, registration.reload)

    assert_equal "Your spot in Cut night is confirmed", mail.subject
    assert_match(/Booked for: Sam Shared/, mail.text_part.body.to_s)
    assert_match(/Status: Confirmed/, mail.text_part.body.to_s)
  end

  test "a registration reference is a padded number" do
    registration = request_spot(@event, @luis)
    assert_equal "R-#{registration.id.to_s.rjust(5, "0")}", registration.reference
  end
end
