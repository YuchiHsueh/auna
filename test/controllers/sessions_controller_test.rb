require "test_helper"

class SessionsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:padel_owner)
    use_tenant(accounts(:padel))
  end

  test "new" do
    get new_session_path
    assert_response :success
    assert_select "h1", "Iniciar sesión"
  end

  test "create with valid credentials" do
    post session_path, params: { email_address: @user.email_address, password: PASSWORD }

    assert_redirected_to root_path
    assert cookies[:session_id]
  end

  test "create with invalid credentials" do
    post session_path, params: { email_address: @user.email_address, password: "wrong" }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id].presence
    follow_redirect!
    assert_select "#alert", "Correo o contraseña incorrectos."
  end

  test "a user of another business cannot sign in here" do
    post session_path, params: { email_address: users(:barber_owner).email_address, password: PASSWORD }

    assert_redirected_to new_session_path
    assert_nil cookies[:session_id].presence
  end

  test "the same email signs in to the right business with that business's password" do
    post session_path, params: { email_address: "shared@example.com", password: "other-password" }
    assert_redirected_to new_session_path

    post session_path, params: { email_address: "shared@example.com", password: PASSWORD }
    assert_redirected_to root_path
    assert_equal users(:padel_shared).id, Session.last.user_id
  end

  test "destroy" do
    sign_in_via_form(@user)

    delete session_path

    assert_redirected_to new_session_path
    assert_empty cookies[:session_id].to_s
  end
end
