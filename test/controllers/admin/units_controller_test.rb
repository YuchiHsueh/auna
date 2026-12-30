require "test_helper"

class Admin::UnitsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @padel = accounts(:padel)
    use_tenant(@padel)
  end

  test "anonymous visitors are sent to sign in" do
    get admin_units_path
    assert_redirected_to new_session_path
  end

  test "customers are turned away" do
    sign_in_via_form(users(:padel_customer))
    get admin_units_path
    assert_redirected_to root_path
    follow_redirect!
    assert_select "#alert", /No tienes permiso/

    assert_no_difference -> { Unit.unscoped.count } do
      post admin_units_path, params: { unit: { name: "Hack", location_id: locations(:padel_main).id, unit_type_id: unit_types(:padel_court).id } }
    end
  end

  test "owners see only their own business's units" do
    sign_in_via_form(users(:padel_owner))
    get admin_units_path

    assert_response :success
    assert_select "li", /Court 1/
    assert_select "li", /Tennis 1/
    assert_select "li", { text: /Chair 1/, count: 0 }
  end

  test "owner creates a unit that inherits its type's defaults" do
    sign_in_via_form(users(:padel_owner))

    assert_difference -> { Unit.unscoped.where(account: @padel).count }, 1 do
      post admin_units_path, params: { unit: { name: "Court 3", location_id: locations(:padel_main).id,
                                                unit_type_id: unit_types(:padel_court).id, capacity: "", slot_minutes: "" } }
    end

    assert_redirected_to admin_units_path
    unit = Unit.unscoped.find_by!(name: "Court 3")
    assert_equal @padel, unit.account
    assert_equal 4, unit.capacity
    assert_equal 60, unit.slot_minutes
  end

  test "create with invalid data re-renders the form" do
    sign_in_via_form(users(:padel_owner))
    post admin_units_path, params: { unit: { name: "", location_id: locations(:padel_main).id, unit_type_id: unit_types(:padel_court).id } }

    assert_response :unprocessable_entity
    assert_select "[role=alert]"
  end

  test "cannot attach a unit to another business's location" do
    sign_in_via_form(users(:padel_owner))

    assert_no_difference -> { Unit.unscoped.count } do
      post admin_units_path, params: { unit: { name: "Sneaky", location_id: locations(:barber_main).id,
                                                unit_type_id: unit_types(:padel_court).id } }
    end
    assert_response :unprocessable_entity
  end

  test "owner updates and deactivates a unit" do
    sign_in_via_form(users(:padel_owner))
    patch admin_unit_path(units(:court_1)), params: { unit: { name: "Center Court", active: "0" } }

    assert_redirected_to admin_units_path
    assert_equal "Center Court", units(:court_1).reload.name
    assert_not units(:court_1).active?
  end

  test "another business's unit cannot be edited" do
    sign_in_via_form(users(:padel_owner))

    get edit_admin_unit_path(units(:chair_1))
    assert_response :not_found

    patch admin_unit_path(units(:chair_1)), params: { unit: { name: "Hijacked" } }
    assert_response :not_found
    assert_equal "Chair 1", units(:chair_1).reload.name
  end


  test "operators cannot manage units, admins can" do
    sign_in_via_form(users(:padel_operator))
    get admin_units_path
    assert_redirected_to root_path
    assert_no_difference -> { Unit.unscoped.count } do
      post admin_units_path, params: { unit: { name: "Hack", location_id: locations(:padel_main).id, unit_type_id: unit_types(:padel_court).id } }
    end

    delete session_path
    sign_in_via_form(users(:padel_admin))
    get admin_units_path
    assert_response :success
  end
end
