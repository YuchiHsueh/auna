require "test_helper"

class PasswordsMailerTest < ActionMailer::TestCase
  test "reset links to the business's own subdomain, in the business's language" do
    user = users(:barber_owner)
    mail = ActsAsTenant.with_tenant(user.account) { PasswordsMailer.reset(user) }

    assert_equal [ user.email_address ], mail.to
    assert_equal "Reset your password at Barber Shop", mail.subject
    assert_match %r{http://barbershop\.localhost[:/]}, mail.body.encoded
    assert_no_match(/padelclub/, mail.body.encoded)
  end

  test "reset is written in Spanish for a Spanish business" do
    user = users(:padel_customer)
    mail = ActsAsTenant.with_tenant(user.account) { PasswordsMailer.reset(user) }

    assert_equal "Restablece tu contraseña en Padel Club", mail.subject
    assert_match %r{http://padelclub\.localhost[:/]}, mail.body.encoded
  end

  test "deliver_later carries the tenant into the background job" do
    user = users(:padel_customer)

    assert_emails 1 do
      perform_enqueued_jobs do
        ActsAsTenant.with_tenant(user.account) { PasswordsMailer.reset(user).deliver_later }
      end
    end
  end
end
