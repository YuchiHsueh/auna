require "test_helper"

class Admin::SettingsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @padel = accounts(:padel)
    use_tenant(@padel)
  end

  test "anonymous visitors are sent to sign in; customers and operators are turned away" do
    get admin_settings_path
    assert_redirected_to new_session_path

    %i[ padel_customer padel_operator ].each do |fixture|
      sign_in_via_form(users(fixture))
      get admin_settings_path
      assert_redirected_to root_path, fixture
      patch admin_settings_path, params: { account: { send_approval_emails: "0" } }
      assert @padel.reload.send_approval_emails?, "#{fixture} must not change settings"
      delete session_path
    end
  end

  test "admins and superadmins see the form with the current value" do
    %i[ padel_admin padel_owner ].each do |fixture|
      sign_in_via_form(users(fixture))
      get admin_settings_path
      assert_response :success
      assert_select "input[type=checkbox][name=?][checked]", "account[send_approval_emails]"
      delete session_path
    end
  end

  test "the confirmation email can be turned off and on again" do
    sign_in_via_form(users(:padel_admin))

    patch admin_settings_path, params: { account: { send_approval_emails: "0" } }
    assert_redirected_to admin_settings_path
    follow_redirect!
    assert_select "#notice", /Configuración guardada/
    assert_not @padel.reload.send_approval_emails?
    assert_select "input[type=checkbox][name=?]:not([checked])", "account[send_approval_emails]"

    patch admin_settings_path, params: { account: { send_approval_emails: "1" } }
    assert @padel.reload.send_approval_emails?
  end

  test "only the allowed setting can be changed" do
    sign_in_via_form(users(:padel_owner))

    patch admin_settings_path, params: { account: { send_approval_emails: "0", name: "Hijacked", subdomain: "evil", locale: "en", time_zone: "UTC" } }

    @padel.reload
    assert_equal "Padel Club", @padel.name
    assert_equal "padelclub", @padel.subdomain
    assert_equal "es", @padel.locale
  end

  test "settings belong to the business of the signed-in admin" do
    barber = accounts(:barber)
    sign_in_via_form(users(:padel_owner))
    patch admin_settings_path, params: { account: { send_approval_emails: "0" } }

    assert_not @padel.reload.send_approval_emails?
    assert barber.reload.send_approval_emails?
  end

  test "the nav links to settings for managers only" do
    sign_in_via_form(users(:padel_operator))
    get root_path
    assert_select "header a[href=?]", admin_settings_path, count: 0

    delete session_path
    sign_in_via_form(users(:padel_admin))
    get root_path
    assert_select "header a[href=?]", admin_settings_path
  end
end
