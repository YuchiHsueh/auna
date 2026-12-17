require "test_helper"

class PasswordsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @user = users(:padel_customer)
    use_tenant(accounts(:padel))
  end

  test "new" do
    get new_password_path
    assert_response :success
  end

  test "create" do
    post passwords_path, params: { email_address: @user.email_address }
    assert_enqueued_email_with PasswordsMailer, :reset, args: [ @user ]
    assert_redirected_to new_session_path

    follow_redirect!
    assert_select "#notice", /instrucciones/
  end

  test "create for an unknown user redirects but sends no mail" do
    post passwords_path, params: { email_address: "missing-user@example.com" }
    assert_enqueued_emails 0
    assert_redirected_to new_session_path
  end

  test "create does not send mail for a user of another business" do
    post passwords_path, params: { email_address: users(:barber_owner).email_address }
    assert_enqueued_emails 0
  end

  test "edit" do
    get edit_password_path(@user.password_reset_token)
    assert_response :success
  end

  test "edit with invalid password reset token" do
    get edit_password_path("invalid token")
    assert_redirected_to new_password_path

    follow_redirect!
    assert_select "#alert", /no es válido o expiró/
  end

  test "a reset token from another business is rejected" do
    token = users(:barber_owner).password_reset_token
    get edit_password_path(token)
    assert_redirected_to new_password_path
  end

  test "update" do
    assert_changes -> { @user.reload.password_digest } do
      put password_path(@user.password_reset_token), params: { password: "new-password-1", password_confirmation: "new-password-1" }
      assert_redirected_to new_session_path
    end

    follow_redirect!
    assert_select "#notice", /actualizada/
  end

  test "update with non matching passwords" do
    token = @user.password_reset_token
    assert_no_changes -> { @user.reload.password_digest } do
      put password_path(token), params: { password: "no-match-1", password_confirmation: "match-2" }
      assert_redirected_to edit_password_path(token)
    end

    follow_redirect!
    assert_select "#alert", /no coinciden/
  end
end
