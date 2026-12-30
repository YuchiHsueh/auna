require "test_helper"

# Google sign-in across subdomains. Google itself is faked; what matters here is that our
# side is safe: tenants stay separated, the round trip is bound to one browser, and linking by
# email cannot be used to take over an account.
class GoogleAuthTest < ActionDispatch::IntegrationTest
  setup do
    @padel = accounts(:padel)
    @barber = accounts(:barber)
  end

  # --- availability ------------------------------------------------------------------

  test "without credentials there is no Google button and the flow is refused" do
    use_tenant(@padel)
    get new_session_path
    assert_select "a[href=?]", google_auth_path, count: 0

    get google_auth_path
    assert_redirected_to new_session_path
    assert_nil cookies[:google_oauth_nonce]
  end

  test "with credentials both the sign-in and sign-up pages offer Google" do
    GoogleOauth.current = FakeGoogle.new
    use_tenant(@padel)

    get new_session_path
    assert_select "a[href=?][data-turbo=false]", google_auth_path, text: /Continuar con Google/
    get new_registration_path
    assert_select "a[href=?]", google_auth_path
  end

  # --- step 1: start -----------------------------------------------------------------

  test "start sends the browser to Google with a signed state naming the business" do
    GoogleOauth.current = FakeGoogle.new
    use_tenant(@padel)

    get google_auth_path

    assert_response :redirect
    assert_match %r{\Ahttps://accounts\.google\.com/}, response.location
    state = GoogleOauth::State.read(Rack::Utils.parse_query(URI(response.location).query)["state"])
    assert_equal "padelclub", state["sub"]
    assert_equal cookies[:google_oauth_nonce], state["nonce"]
  end

  # --- step 2: callback on the platform host ------------------------------------------

  test "the callback rejects a missing, tampered or expired state" do
    GoogleOauth.current = FakeGoogle.new(google_profile)
    host! "localhost"

    get google_auth_callback_path, params: { code: "abc" }
    assert_response :bad_request

    state = GoogleOauth::State.issue(subdomain: "padelclub", nonce: "n")
    get google_auth_callback_path, params: { code: "abc", state: state.sub(/.\z/) { |c| c == "a" ? "b" : "a" } }
    assert_response :bad_request

    travel 11.minutes do
      get google_auth_callback_path, params: { code: "abc", state: state }
      assert_response :bad_request
    end
  end

  test "the callback is only served on the platform host" do
    GoogleOauth.current = FakeGoogle.new(google_profile)
    use_tenant(@padel)
    get google_auth_callback_path, params: { code: "abc", state: GoogleOauth::State.issue(subdomain: "padelclub", nonce: "n") }
    assert_response :not_found
  end

  test "the callback ignores a state naming a business that does not exist" do
    GoogleOauth.current = FakeGoogle.new(google_profile)
    host! "localhost"
    get google_auth_callback_path, params: { code: "abc", state: GoogleOauth::State.issue(subdomain: "ghost", nonce: "n") }
    assert_response :not_found
  end

  test "the callback hands back to the business's own subdomain, never a host from the request" do
    GoogleOauth.current = FakeGoogle.new(google_profile)
    host! "localhost"

    get google_auth_callback_path, params: { code: "abc", host: "evil.com", state: GoogleOauth::State.issue(subdomain: "padelclub", nonce: "n") }

    assert_match %r{\Ahttp://padelclub\.localhost/auth/google/finish\?token=}, response.location
  end

  test "a person who denies access at Google lands back on the sign-in page with a message" do
    GoogleOauth.current = FakeGoogle.new
    host! "localhost"
    get google_auth_callback_path, params: { error: "access_denied", state: GoogleOauth::State.issue(subdomain: "padelclub", nonce: "n") }
    assert_match %r{\Ahttp://padelclub\.localhost/auth/google/finish\?error=cancelled}, response.location

    use_tenant(@padel)
    get response.location
    assert_redirected_to new_session_path
    follow_redirect!
    assert_select "#alert", /Cancelaste/
  end

  test "a Google failure surfaces as a friendly error, not a crash" do
    GoogleOauth.current = FakeGoogle.new.tap { |google| google.fail = true }
    host! "localhost"
    get google_auth_callback_path, params: { code: "abc", state: GoogleOauth::State.issue(subdomain: "padelclub", nonce: "n") }

    use_tenant(@padel)
    get response.location
    follow_redirect!
    assert_select "#alert", /No pudimos iniciar sesión con Google/
  end

  # --- step 3: finish on the business's subdomain ---------------------------------------

  test "a new Google user becomes a customer of that business only, and must complete their profile" do
    assert_difference -> { User.unscoped.where(account: @padel).count }, 1 do
      assert_no_difference -> { User.unscoped.where(account: @barber).count } do
        sign_in_with_google(@padel, google_profile)
      end
    end

    assert_redirected_to edit_profile_path
    user = User.unscoped.find_by!(email_address: "nora@gmail.com")
    assert_equal @padel, user.account
    assert user.customer?
    assert user.email_verified?
    assert_equal "Nora", user.first_name
    assert_not user.profile_complete?
    assert_equal [ [ "google", "g-123" ] ], identities_of(user).pluck(:provider, :uid)
    assert cookies[:session_id].present?

    get root_path
    assert_redirected_to edit_profile_path
  end

  test "a returning Google user signs in to the same account without a duplicate" do
    sign_in_with_google(@padel, google_profile)
    user = User.unscoped.find_by!(email_address: "nora@gmail.com")
    user.update!(last_name: "Gomez", phone: "999111222", dni: "12345678")
    delete session_path

    assert_no_difference -> { User.unscoped.count } do
      sign_in_with_google(@padel, google_profile)
    end
    assert_redirected_to root_url
    assert_equal user.id, Session.order(:id).last.user_id
  end

  test "the same Google account at two businesses is two separate users" do
    sign_in_with_google(@padel, google_profile)
    delete session_path
    sign_in_with_google(@barber, google_profile)

    nora = User.unscoped.where(email_address: "nora@gmail.com")
    assert_equal [ @padel.id, @barber.id ].sort, nora.pluck(:account_id).sort
    assert_equal 2, Identity.unscoped.where(uid: "g-123").count
  end

  test "Google links to an existing verified user with the same email" do
    owner = users(:padel_owner)

    assert_no_difference -> { User.unscoped.count } do
      sign_in_with_google(@padel, google_profile(email: owner.email_address))
    end

    assert_equal [ "g-123" ], identities_of(owner).pluck(:uid)
    assert_redirected_to root_url
    assert_equal owner.id, Session.order(:id).last.user_id
    in_tenant(@padel) { assert User.authenticate_by(email_address: owner.email_address, password: PASSWORD), "verified users keep their password" }
  end

  test "linking Google to an unverified password account revokes that password and its sessions" do
    # Someone registered luis@example.com with a password but never proved they own the inbox.
    luis = users(:padel_unverified)
    squatter_session = luis.sessions.create!
    assert_not luis.email_verified?

    sign_in_with_google(@padel, google_profile(email: "una@example.com", uid: "g-luis"))

    luis.reload
    assert luis.email_verified?
    assert_equal [ "g-luis" ], identities_of(luis).pluck(:uid)
    assert_not Session.exists?(squatter_session.id), "old sessions must be signed out"
    in_tenant(@padel) { assert_nil User.authenticate_by(email_address: "una@example.com", password: PASSWORD), "the old password must stop working" }
    assert_equal luis.id, Session.order(:id).last.user_id
  end

  test "an email Google has not verified is refused" do
    assert_no_difference -> { User.unscoped.count } do
      assert_no_difference -> { Identity.unscoped.count } do
        sign_in_with_google(@padel, google_profile(email_verified: false))
      end
    end

    assert_redirected_to new_session_path
    follow_redirect!
    assert_select "#alert", /no está verificado/
    assert_nil cookies[:session_id].presence
  end

  test "an unverified Google email cannot be used to take over an existing account" do
    assert_no_difference -> { Identity.unscoped.count } do
      sign_in_with_google(@padel, google_profile(email: "owner@padel.test", email_verified: false))
    end
    assert_empty identities_of(users(:padel_owner))
    assert_nil cookies[:session_id].presence
  end

  # --- the round trip is bound to the browser that started it ----------------------------

  test "a finish link opened in a browser that never started the flow is refused (login CSRF)" do
    token = GoogleOauth::Handoff.seal(account_id: @padel.id, nonce: "attacker-nonce", profile: google_profile)
    use_tenant(@padel)

    assert_no_difference -> { User.unscoped.count } do
      get google_auth_finish_path(token: token)
    end
    assert_redirected_to new_session_path
    assert_nil cookies[:session_id].presence
  end

  test "a nonce that does not match the browser's cookie is refused" do
    GoogleOauth.current = FakeGoogle.new(google_profile)
    use_tenant(@padel)
    get google_auth_path # this browser's nonce

    token = GoogleOauth::Handoff.seal(account_id: @padel.id, nonce: "someone-elses", profile: google_profile)
    assert_no_difference -> { User.unscoped.count } do
      get google_auth_finish_path(token: token)
    end
    assert_redirected_to new_session_path
  end

  test "an empty nonce never matches a browser that has no nonce cookie" do
    token = GoogleOauth::Handoff.seal(account_id: @padel.id, nonce: "", profile: google_profile)
    use_tenant(@padel)

    assert_no_difference -> { User.unscoped.count } do
      get google_auth_finish_path(token: token)
    end
    assert_redirected_to new_session_path
    assert_nil cookies[:session_id].presence
  end

  test "a tampered or garbage token is refused" do
    GoogleOauth.current = FakeGoogle.new(google_profile)
    use_tenant(@padel)
    get google_auth_path

    [ "garbage", "", GoogleOauth::Handoff.seal(account_id: @padel.id, nonce: "n", profile: google_profile).reverse ].each do |token|
      get google_auth_finish_path(token: token)
      assert_redirected_to new_session_path
    end
    assert_equal 0, User.unscoped.where(email_address: "nora@gmail.com").count
  end

  test "a finish link cannot be replayed" do
    finish_url = sign_in_with_google(@padel, google_profile)
    delete session_path
    sessions_before = Session.count

    get finish_url

    assert_redirected_to new_session_path
    assert_equal sessions_before, Session.count
    assert_nil cookies[:session_id].presence
  end

  test "an expired handoff is refused" do
    GoogleOauth.current = FakeGoogle.new(google_profile)
    use_tenant(@padel)
    get google_auth_path
    nonce = cookies[:google_oauth_nonce]
    token = GoogleOauth::Handoff.seal(account_id: @padel.id, nonce: nonce, profile: google_profile)

    travel 3.minutes do
      get google_auth_finish_path(token: token)
    end
    assert_redirected_to new_session_path
    assert_equal 0, User.unscoped.where(email_address: "nora@gmail.com").count
  end

  test "a handoff made for one business cannot sign in on another" do
    GoogleOauth.current = FakeGoogle.new(google_profile)
    use_tenant(@barber)
    get google_auth_path
    nonce = cookies[:google_oauth_nonce]

    token = GoogleOauth::Handoff.seal(account_id: @padel.id, nonce: nonce, profile: google_profile)
    assert_no_difference -> { User.unscoped.count } do
      get google_auth_finish_path(token: token)
    end
    assert_redirected_to new_session_path
    assert_nil cookies[:session_id].presence
  end

  private
    def identities_of(user)
      Identity.unscoped.where(user_id: user.id)
    end

    # Runs the whole round trip like a browser would; returns the finish URL.
    def sign_in_with_google(account, profile)
      GoogleOauth.current = FakeGoogle.new(profile)

      use_tenant(account)
      get google_auth_path
      state = Rack::Utils.parse_query(URI(response.location).query)["state"]

      host! "localhost"
      get google_auth_callback_path, params: { code: "abc", state: state }
      finish_url = response.location

      use_tenant(account)
      get finish_url
      finish_url
    end
end
