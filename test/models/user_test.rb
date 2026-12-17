require "test_helper"

class UserTest < ActiveSupport::TestCase
  def new_user(**attrs)
    User.new({ first_name: "Eva", last_name: "Ruiz", email_address: "eva@example.com", phone: "+51999111222",
               dni: "12345678", password: PASSWORD }.merge(attrs))
  end

  test "email is unique within an account" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      dup = new_user(email_address: "LUIS@example.com")
      assert_not dup.valid?
      assert_includes dup.errors[:email_address], I18n.t("errors.messages.taken")
    end
  end

  test "the same email can exist in different accounts" do
    ActsAsTenant.with_tenant(accounts(:barber)) do
      assert new_user(email_address: "luis@example.com").valid?
    end
    assert_equal 2, User.unscoped.where(email_address: "shared@example.com").count
  end

  test "new users get the current tenant and default to customer" do
    ActsAsTenant.with_tenant(accounts(:barber)) do
      user = new_user.tap(&:save!)
      assert_equal accounts(:barber), user.account
      assert user.customer?
    end
  end

  test "password must be at least 8 characters" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      assert_not new_user(password: "short").valid?
    end
  end

  test "registering requires last name, phone and DNI" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      user = new_user(last_name: nil, phone: nil, dni: nil)
      assert_not user.valid?(:registration)
      assert_equal %i[ dni last_name phone ], user.errors.attribute_names.sort
    end
  end

  test "without a registration context the extra data is optional (Google sign-up)" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      user = new_user(last_name: nil, phone: nil, dni: nil)
      assert user.valid?
      assert_not user.profile_complete?
    end
  end

  test "first name is always required" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      assert_not new_user(first_name: "").valid?
    end
  end

  test "phone is normalized and validated" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      assert_equal "+51999111222", new_user(phone: " +51 (999) 111-222 ").phone
      assert new_user(phone: "999 111 222").valid?(:registration)
      assert_not new_user(phone: "abc").valid?
      assert_not new_user(phone: "12345").valid?
      assert_not new_user(phone: "+" + "1" * 16).valid?
    end
  end

  test "DNI is normalized and validated" do
    ActsAsTenant.with_tenant(accounts(:padel)) do
      assert_equal "12345678K", new_user(dni: "12.345.678-k").dni
      assert new_user(dni: "1234567A").valid?(:registration)
      assert_not new_user(dni: "12").valid?
      assert_not new_user(dni: "1234 5678 !").valid?
    end
  end

  test "full_name joins first and last name and copes with a missing last name" do
    assert_equal "Ana Owner", users(:padel_owner).full_name
    assert_equal "Gala", users(:padel_incomplete).full_name
  end

  test "profile_complete? needs last name, phone and DNI" do
    assert users(:padel_owner).profile_complete?
    assert_not users(:padel_incomplete).profile_complete?
  end

  test "manager? is true for owners and admins only" do
    assert users(:padel_owner).manager?
    assert_not users(:padel_customer).manager?
  end
end
