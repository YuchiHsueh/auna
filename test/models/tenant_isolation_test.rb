require "test_helper"

# The most important tests in the app: one business must never see another's data.
class TenantIsolationTest < ActiveSupport::TestCase
  test "querying tenant data without a tenant raises instead of leaking every account" do
    assert_raises(ActsAsTenant::Errors::NoTenantSet) { User.all.to_a }
    assert_raises(ActsAsTenant::Errors::NoTenantSet) { User.find_by(email_address: "owner@padel.test") }
  end

  test "a tenant only sees its own users" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      assert_equal accounts(:padel).users.pluck(:id).sort, User.pluck(:id).sort
      assert_not_includes User.pluck(:id), users(:barber_owner).id
    end

    ActsAsTenant.with_tenant(accounts(:barber)) do
      assert_not_includes User.pluck(:id), users(:padel_owner).id
    end
  end

  test "finding another tenant's user by id fails" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      assert_raises(ActiveRecord::RecordNotFound) { User.find(users(:barber_owner).id) }
    end
  end

  test "a user cannot be moved into another tenant" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      user = User.new(first_name: "X", email_address: "x@example.com", password: PASSWORD, account: accounts(:barber))
      assert_not user.valid?
    end
  end

  test "authenticate_by only matches users of the current tenant" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      assert User.authenticate_by(email_address: "owner@padel.test", password: PASSWORD)
      assert_nil User.authenticate_by(email_address: "owner@barber.test", password: PASSWORD)
    end
  end

  test "same email, same-looking login, resolves to the right tenant's user" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      assert_equal users(:padel_shared), User.authenticate_by(email_address: "shared@example.com", password: PASSWORD)
      assert_nil User.authenticate_by(email_address: "shared@example.com", password: "other-password")
    end
    ActsAsTenant.with_tenant(accounts(:barber)) do
      assert_equal users(:barber_shared), User.authenticate_by(email_address: "shared@example.com", password: "other-password")
    end
  end
end
