require "test_helper"

class EmailVerificationsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @padel = accounts(:padel)
    @una = users(:padel_unverified)
    use_tenant(@padel)
  end

  def token_for(user)
    in_tenant(user.account) { user.generate_token_for(:email_verification) }
  end

  def verified?(user)
    User.unscoped.find(user.id).email_verified?
  end

  # --- signing up ------------------------------------------------------------------------

  test "signing up emails a confirmation link and leaves the address unconfirmed" do
    assert_enqueued_email_with EmailVerificationsMailer, :confirm, args: ->(args) { args.first.is_a?(User) } do
      post registration_path, params: { user: { first_name: "Nora", last_name: "New", email_address: "nora@example.com",
                                                phone: "+51999111222", dni: "30000001", password: PASSWORD, password_confirmation: PASSWORD } }
    end

    follow_redirect!
    assert_select "#notice", /nora@example\.com/
    assert_not verified?(User.unscoped.find_by!(email_address: "nora@example.com"))
  end

  # --- opening and confirming the link ----------------------------------------------------

  test "opening the link does not confirm anything: it asks for a click" do
    token = token_for(@una)

    get email_verification_confirmation_path(token)

    assert_response :success
    assert_select "form[action=?] button", email_verification_confirmation_path(token), text: /Confirmar mi correo/
    assert_not verified?(@una), "a mail scanner or link preview must not use up the link"
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_equal "no-referrer", response.headers["Referrer-Policy"]
  end

  test "pressing the button confirms the address, even from another browser, and does not sign anyone in" do
    token = token_for(@una)

    patch email_verification_confirmation_path(token)

    assert_redirected_to new_session_path
    follow_redirect!
    assert_select "#notice", /correo está confirmado/
    assert verified?(@una)
    assert_equal 0, Session.unscoped.where(user_id: @una.id).count, "confirming must not log anyone in"
  end

  test "the link works once: a second use is refused" do
    token = token_for(@una)
    patch email_verification_confirmation_path(token)
    assert verified?(@una)

    get email_verification_confirmation_path(token)
    assert_response :gone
    assert_select "h1", /ya no sirve/

    original = User.unscoped.find(@una.id).email_verified_at
    travel 1.hour do
      patch email_verification_confirmation_path(token)
      assert_response :gone
    end
    assert_equal original, User.unscoped.find(@una.id).email_verified_at, "a replay must not touch the record"
  end

  test "an expired link is refused" do
    token = token_for(@una)

    travel 3.days do
      get email_verification_confirmation_path(token)
      assert_response :gone
      patch email_verification_confirmation_path(token)
      assert_response :gone
    end
    assert_not verified?(@una)
  end

  test "forged or mangled tokens are refused" do
    token = token_for(@una)

    [ token + "x", token.reverse, "garbage", token.sub(/--.*/, "--" + "0" * 40) ].each do |bad|
      patch email_verification_confirmation_path(bad)
      assert_response :gone
    end
    assert_not verified?(@una)
  end

  test "a link made for one business does nothing on another's subdomain" do
    token = token_for(@una)
    use_tenant(accounts(:barber))

    patch email_verification_confirmation_path(token)

    assert_response :gone
    assert_not verified?(@una)
  end

  test "someone else's link cannot be used while signed in as another user" do
    token = token_for(@una)
    sign_in_via_form(users(:padel_customer))

    patch email_verification_confirmation_path(token)

    assert verified?(@una), "the link confirms its own address"
    assert_equal users(:padel_customer).email_verified_at, User.unscoped.find(users(:padel_customer).id).email_verified_at
  end

  test "someone who is signed in with an incomplete profile can still confirm" do
    incomplete = users(:padel_incomplete)
    in_tenant(@padel) { incomplete.update_column(:email_verified_at, nil) }
    sign_in_via_form(incomplete)

    patch email_verification_confirmation_path(token_for(incomplete))

    assert_redirected_to root_path
    assert verified?(incomplete)
  end

  test "an already confirmed user who follows an old link is told so" do
    token = token_for(@una)
    patch email_verification_confirmation_path(token)
    sign_in_via_form(@una)

    get email_verification_confirmation_path(token)

    assert_response :gone
    assert_select "h1", /ya está confirmado/
  end

  # --- resending --------------------------------------------------------------------------

  test "resending needs a signed-in user" do
    assert_no_enqueued_emails { post email_verification_path }
    assert_redirected_to new_session_path
  end

  test "an unconfirmed user can ask for a new link" do
    sign_in_via_form(@una)

    assert_enqueued_email_with EmailVerificationsMailer, :confirm, args: [ @una ] do
      post email_verification_path
    end
    assert_redirected_to root_path
    follow_redirect!
    assert_select "#notice", /una@example\.com/
  end

  test "a confirmed user gets no new link" do
    sign_in_via_form(users(:padel_customer))

    assert_no_enqueued_emails { post email_verification_path }
  end

  test "the old link keeps working until the new one is used, then both die" do
    old = token_for(@una)
    new = token_for(@una)
    patch email_verification_confirmation_path(new)

    get email_verification_confirmation_path(old)
    assert_response :gone
  end

  # --- what an unconfirmed user can do -------------------------------------------------------

  test "an unconfirmed user sees a banner on every page" do
    sign_in_via_form(@una)

    get events_path
    assert_select "#email-banner", /Confirma tu correo \(una@example\.com\)/
    assert_select "#email-banner form[action=?]", email_verification_path

    delete session_path
    sign_in_via_form(users(:padel_customer))
    get events_path
    assert_select "#email-banner", count: 0
  end

  test "an unconfirmed user cannot request a spot, in the page or by posting" do
    event = published_event([ units(:court_1) ])
    sign_in_via_form(@una)

    get event_path(event)
    assert_select "form[action=?]", event_reservation_path(event), count: 0
    assert_select "aside", /Confirma tu correo/

    post event_reservation_path(event), params: { reservation: { spots: 1 } }
    assert_redirected_to event_path(event)
    follow_redirect!
    assert_select "#alert", /Confirma tu correo/
    assert_equal 0, Registration.unscoped.where(user_id: @una.id).count
  end

  test "once confirmed, the same user can request" do
    event = published_event([ units(:court_1) ])
    sign_in_via_form(@una)
    patch email_verification_confirmation_path(token_for(@una))

    post event_reservation_path(event), params: { reservation: { spots: 1 } }

    assert_equal 1, Registration.unscoped.where(user_id: @una.id).count
  end

  test "the admin inbox shows whether the player's email is confirmed" do
    event = published_event([ units(:court_1) ])
    request_spot(event, @una)
    request_spot(event, users(:padel_customer))
    sign_in_via_form(users(:padel_owner))

    get admin_registrations_path

    assert_select "dd", text: /una@example\.com\s*sin verificar/
    assert_select "dd", text: /luis@example\.com\s*✓ verificado/
  end
end
