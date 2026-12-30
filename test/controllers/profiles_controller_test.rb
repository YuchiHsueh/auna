require "test_helper"

class ProfilesControllerTest < ActionDispatch::IntegrationTest
  setup { use_tenant(accounts(:padel)) }

  test "anonymous visitors are sent to sign in" do
    get edit_profile_path
    assert_redirected_to new_session_path
  end

  test "a user with incomplete data is sent to complete it before anything else" do
    sign_in_via_form(users(:padel_incomplete))

    get root_path
    assert_redirected_to edit_profile_path
    follow_redirect!
    assert_response :success
    assert_select "#notice", /Completa tus datos/
  end

  test "completing the profile unlocks the site and returns to where the user was going" do
    user = users(:padel_incomplete)
    sign_in_via_form(user)
    get root_path # remembers where they were headed

    patch profile_path, params: { user: { last_name: "Lopez", phone: "999 888 777", dni: "55.555.555" } }

    assert_redirected_to root_url
    user.reload
    assert user.profile_complete?
    assert_equal "999888777", user.phone
    assert_equal "55555555", user.dni

    get root_path
    assert_response :success
  end

  test "invalid data is rejected and keeps the user on the form" do
    user = users(:padel_incomplete)
    sign_in_via_form(user)

    patch profile_path, params: { user: { last_name: "Lopez", phone: "nope", dni: "5" } }

    assert_response :unprocessable_entity
    assert_select "[role=alert] li"
    assert_not user.reload.profile_complete?
  end

  test "email, role and verification cannot be changed from the profile" do
    user = users(:padel_unverified)
    sign_in_via_form(user)

    patch profile_path, params: { user: { first_name: "Luisito", email_address: "evil@example.com", role: "superadmin", email_verified_at: Time.current } }

    user.reload
    assert_equal "Luisito", user.first_name
    assert_equal "una@example.com", user.email_address
    assert user.customer?
    assert_not user.email_verified?
  end

  test "complete users are not interrupted" do
    sign_in_via_form(users(:padel_customer))
    get root_path
    assert_response :success
  end

  test "the nav shows the full name linking to the profile" do
    sign_in_via_form(users(:padel_customer))
    get root_path
    assert_select "nav a[href=?]", edit_profile_path, text: "Luis Player"
  end

  test "an incomplete user can still sign out and switch language" do
    sign_in_via_form(users(:padel_incomplete))

    get locale_path("en"), headers: { "HTTP_REFERER" => "http://padelclub.localhost/profile/edit" }
    assert_redirected_to "http://padelclub.localhost/profile/edit"

    delete session_path
    assert_redirected_to new_session_path
    assert_empty cookies[:session_id].to_s
  end
end
