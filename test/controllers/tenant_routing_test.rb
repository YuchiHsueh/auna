require "test_helper"

class TenantRoutingTest < ActionDispatch::IntegrationTest
  test "a business home page is served on its subdomain" do
    use_tenant(accounts(:padel))
    get root_path
    assert_response :success
    assert_select "h1", "Bienvenido a Padel Club"
  end

  test "each business gets its own data and branding" do
    use_tenant(accounts(:barber))
    get root_path
    assert_select "h1", "Welcome to Barber Shop"
    assert_select "html[lang=en]"
  end

  test "an unknown subdomain is a 404" do
    host! "nobody.localhost"
    get root_path
    assert_response :not_found
  end

  test "the bare platform host serves only the platform page" do
    host! "localhost"
    get root_path
    assert_response :success
    assert_select "h1", "Auna"

    get new_session_path
    assert_response :not_found

    get new_registration_path
    assert_response :not_found
  end

  test "a foreign host is not treated as a tenant" do
    host! "padelclub.evil.com"
    get new_session_path
    assert_response :not_found
  end

  test "a session cookie from one business does not authenticate on another" do
    sign_in_via_form(users(:padel_owner))
    stolen = cookies[:session_id]
    assert stolen.present?

    use_tenant(accounts(:barber))
    cookies[:session_id] = stolen
    get root_path

    assert_response :success
    assert_select "form[action=?]", session_path, count: 0
    assert_select "a[href=?]", new_session_path
  end

  test "authentication is required to reach nothing yet, but sign-in state is per business" do
    sign_in_via_form(users(:padel_owner))
    get root_path
    assert_select "nav", /Ana Owner/

    use_tenant(accounts(:barber))
    get root_path
    assert_select "nav", { text: /Ana Owner/, count: 0 }
  end

  test "locale defaults to the business's language and can be switched" do
    use_tenant(accounts(:padel))
    get root_path
    assert_select "html[lang=es]"

    get locale_path("en"), headers: { "HTTP_REFERER" => "http://padelclub.localhost/" }
    assert_redirected_to "http://padelclub.localhost/"
    follow_redirect!
    assert_select "html[lang=en]"
    assert_select "h1", "Welcome to Padel Club"
  end

  test "an unsupported locale is ignored" do
    use_tenant(accounts(:padel))
    get locale_path("fr")
    follow_redirect!
    assert_select "html[lang=es]"
  end
end
