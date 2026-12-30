require "test_helper"

class RegistrationsControllerTest < ActionDispatch::IntegrationTest
  setup { use_tenant(accounts(:padel)) }

  test "new asks for the basic data" do
    get new_registration_path
    assert_response :success
    %w[ first_name last_name email_address phone dni password password_confirmation ].each do |field|
      assert_select "input[name=?]", "user[#{field}]"
    end
  end

  test "create makes a customer in the current business and signs them in" do
    assert_difference -> { User.unscoped.where(account: accounts(:padel)).count }, 1 do
      post registration_path, params: { user: valid_params }
    end

    user = User.unscoped.find_by!(email_address: "nuevo@example.com")
    assert_equal accounts(:padel), user.account
    assert user.customer?
    assert_equal [ "Nuevo", "Jugador", "+51999111222", "12345678K" ], [ user.first_name, user.last_name, user.phone, user.dni ]
    assert user.profile_complete?
    assert_not user.email_verified?
    assert_redirected_to root_path
    assert cookies[:session_id]
  end

  test "phone and DNI are cleaned up before saving" do
    post registration_path, params: { user: valid_params.merge(phone: " +51 (999) 111-222", dni: "12.345.678-k") }

    user = User.unscoped.find_by!(email_address: "nuevo@example.com")
    assert_equal "+51999111222", user.phone
    assert_equal "12345678K", user.dni
  end

  %w[ first_name last_name phone dni ].each do |field|
    test "create requires #{field}" do
      assert_no_difference -> { User.unscoped.count } do
        post registration_path, params: { user: valid_params.merge(field => "") }
      end
      assert_response :unprocessable_entity
      assert_select "[role=alert] li"
    end
  end

  test "create rejects an invalid phone or DNI" do
    assert_no_difference -> { User.unscoped.count } do
      post registration_path, params: { user: valid_params.merge(phone: "not-a-phone") }
      assert_response :unprocessable_entity
      post registration_path, params: { user: valid_params.merge(dni: "!!") }
      assert_response :unprocessable_entity
    end
  end

  test "create ignores role, account and verification params" do
    post registration_path, params: { user: valid_params.merge(role: "superadmin", account_id: accounts(:barber).id, email_verified_at: Time.current) }

    user = User.unscoped.find_by!(email_address: "nuevo@example.com")
    assert user.customer?
    assert_equal accounts(:padel), user.account
    assert_not user.email_verified?
  end

  test "create rejects a duplicate email in the same business" do
    assert_no_difference -> { User.unscoped.count } do
      post registration_path, params: { user: valid_params.merge(email_address: "luis@example.com") }
    end
    assert_response :unprocessable_entity
    assert_select "[role=alert] li", /Correo electrónico/
  end

  test "create allows an email already used at another business" do
    assert_difference -> { User.unscoped.where(account: accounts(:padel)).count }, 1 do
      post registration_path, params: { user: valid_params.merge(email_address: "owner@barber.test") }
    end
    assert_redirected_to root_path
  end

  test "create rejects mismatched or short passwords" do
    assert_no_difference -> { User.unscoped.count } do
      post registration_path, params: { user: valid_params.merge(password_confirmation: "different") }
      assert_response :unprocessable_entity
      post registration_path, params: { user: valid_params.merge(password: "short", password_confirmation: "short") }
      assert_response :unprocessable_entity
    end
  end

  private
    def valid_params
      { first_name: "Nuevo", last_name: "Jugador", email_address: "nuevo@example.com", phone: "+51999111222",
        dni: "12345678k", password: PASSWORD, password_confirmation: PASSWORD }
    end
end
