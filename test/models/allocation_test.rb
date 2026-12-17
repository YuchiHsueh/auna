require "test_helper"

class AllocationTest < ActiveSupport::TestCase
  setup { @padel = accounts(:padel) }

  def maintenance(unit, from, to, state: :locked)
    in_tenant(@padel) { Allocation.create!(unit: unit, kind: :maintenance, state: state, starts_at: hour(from), ends_at: hour(to)) }
  end

  test "two locked allocations cannot overlap on the same unit" do
    maintenance(units(:court_1), 18, 20)

    in_tenant(@padel) do
      clash = Allocation.new(unit: units(:court_1), kind: :maintenance, state: :locked, starts_at: hour(19), ends_at: hour(21))
      assert_not clash.valid?
      assert_includes clash.errors.full_messages.join, "Court 1"
    end
  end

  test "the database itself rejects overlapping locked allocations, even without validations" do
    maintenance(units(:court_1), 18, 20)

    error = assert_raises(ActiveRecord::StatementInvalid) do
      Allocation.transaction(requires_new: true) do
        in_tenant(@padel) do
          Allocation.new(unit: units(:court_1), kind: :maintenance, state: :locked, starts_at: hour(19), ends_at: hour(21))
                    .save!(validate: false)
        end
      end
    end
    assert_kind_of PG::ExclusionViolation, error.cause
  end

  test "back-to-back allocations are fine" do
    maintenance(units(:court_1), 18, 19)
    assert maintenance(units(:court_1), 19, 20).persisted?
    assert maintenance(units(:court_1), 17, 18).persisted?
  end

  test "different units can be locked for the same time" do
    maintenance(units(:court_1), 18, 20)
    assert maintenance(units(:court_2), 18, 20).persisted?
  end

  test "planned allocations neither block nor are blocked" do
    maintenance(units(:court_1), 18, 20)
    assert maintenance(units(:court_1), 18, 20, state: :planned).persisted?
    assert maintenance(units(:court_1), 19, 21, state: :planned).persisted?
  end

  test "times must sit on the unit's slot grid" do
    in_tenant(@padel) do
      half_past = Allocation.new(unit: units(:court_1), kind: :maintenance, starts_at: hour(18, 30), ends_at: hour(19, 30))
      assert_not half_past.valid?
      assert half_past.errors.key?(:starts_at)

      ninety_minutes = Allocation.new(unit: units(:court_1), kind: :maintenance, starts_at: hour(18), ends_at: hour(19, 30))
      assert_not ninety_minutes.valid?
      assert ninety_minutes.errors.key?(:ends_at)

      assert Allocation.new(unit: units(:court_1), kind: :maintenance, starts_at: hour(18), ends_at: hour(21)).valid?
    end
  end

  test "a 30 minute unit accepts half hours" do
    in_tenant(accounts(:barber)) do
      allocation = Allocation.new(unit: units(:chair_1), kind: :maintenance,
                                  starts_at: hour(10, 30, account: accounts(:barber)), ends_at: hour(11, account: accounts(:barber)))
      assert allocation.valid?, allocation.errors.full_messages.to_sentence
    end
  end

  test "ends_at must be after starts_at" do
    in_tenant(@padel) do
      assert_not Allocation.new(unit: units(:court_1), kind: :maintenance, starts_at: hour(20), ends_at: hour(18)).valid?
    end
  end

  test "an event allocation needs an event and a rental needs a renter" do
    in_tenant(@padel) do
      assert_not Allocation.new(unit: units(:court_1), kind: :event, starts_at: hour(18), ends_at: hour(19)).valid?
      assert_not Allocation.new(unit: units(:court_1), kind: :rental, starts_at: hour(18), ends_at: hour(19)).valid?
      assert Allocation.new(unit: units(:court_1), kind: :rental, user: users(:padel_customer),
                            starts_at: hour(18), ends_at: hour(19)).valid?
    end
  end

  test "the database rejects an allocation whose unit belongs to another business" do
    assert_raises(ActiveRecord::InvalidForeignKey) do
      Allocation.transaction(requires_new: true) do
        ActsAsTenant.without_tenant do
          Allocation.insert_all!([ { account_id: accounts(:barber).id, unit_id: units(:court_1).id, kind: "maintenance",
                                     state: "locked", starts_at: hour(18), ends_at: hour(19),
                                     created_at: Time.current, updated_at: Time.current } ])
        end
      end
    end
  end
end
