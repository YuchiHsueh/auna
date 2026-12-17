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
end
