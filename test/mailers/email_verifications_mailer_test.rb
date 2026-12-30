require "test_helper"

class EmailVerificationsMailerTest < ActionMailer::TestCase
  test "the email links to the business's own subdomain with a working token" do
    user = users(:padel_unverified)
    mail = EmailVerificationsMailer.confirm(user).message

    assert_equal [ "una@example.com" ], mail.to
    assert_equal "Confirma tu correo en Padel Club", mail.subject
    url = mail.text_part.body.to_s[%r{http://padelclub\.localhost/email_verification/\S+}]
    assert url, "has a link on the tenant's subdomain"
    token = url.split("/").last
    assert_equal user, in_tenant(accounts(:padel)) { User.find_by_token_for(:email_verification, token) }
    assert_includes mail.html_part.body.to_s, url
  end

  test "it is written in the business's language" do
    mail = EmailVerificationsMailer.confirm(users(:barber_owner)).message

    assert_equal "Confirm your email at Barber Shop", mail.subject
    assert_match(%r{http://barbershop\.localhost/email_verification/}, mail.text_part.body.to_s)
    assert_match(/works once/, mail.text_part.body.to_s)
  end
end
