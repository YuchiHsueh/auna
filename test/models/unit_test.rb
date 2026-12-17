require "test_helper"

class UnitTest < ActiveSupport::TestCase
  test "a new unit inherits capacity and slot length from its unit type" do
    in_tenant(accounts(:padel)) do
      unit = Unit.create!(name: "Court 9", location: locations(:padel_main), unit_type: unit_types(:padel_court))
      assert_equal 4, unit.capacity
      assert_equal 60, unit.slot_minutes
    end
  end

  test "explicit capacity wins over the unit type" do
    in_tenant(accounts(:padel)) do
      unit = Unit.create!(name: "Court 9", location: locations(:padel_main), unit_type: unit_types(:padel_court), capacity: 2)
      assert_equal 2, unit.capacity
    end
  end

  test "name is unique within a location" do
    in_tenant(accounts(:padel)) do
      dup = Unit.new(name: "Court 1", location: locations(:padel_main), unit_type: unit_types(:padel_court))
      assert_not dup.valid?
    end
  end

  test "slot length must be an allowed value" do
    in_tenant(accounts(:padel)) do
      unit = units(:court_1)
      unit.slot_minutes = 45
      assert_not unit.valid?
    end
  end

  test "the database rejects a unit pointing at another business's location" do
    assert_raises(ActiveRecord::InvalidForeignKey) do
      Unit.transaction(requires_new: true) do
        ActsAsTenant.without_tenant do
          Unit.insert_all!([ { account_id: accounts(:padel).id, location_id: locations(:barber_main).id,
                               unit_type_id: unit_types(:padel_court).id, name: "Sneaky", capacity: 4, slot_minutes: 60,
                               created_at: Time.current, updated_at: Time.current } ])
        end
      end
    end
  end
end
