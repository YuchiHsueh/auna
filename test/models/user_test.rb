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

  test "roles: superadmin and admin manage, operator only works the desk, customer neither" do
    {
      padel_owner: [ true, true ], padel_admin: [ true, true ],
      padel_operator: [ false, true ], padel_customer: [ false, false ]
    }.each do |fixture, (manager, team)|
      user = users(fixture)
      assert_equal manager, user.manager?, "#{fixture} manager?"
      assert_equal team, user.team?, "#{fixture} team?"
    end
  end

  test "there are exactly four roles" do
    assert_equal %w[ customer operator admin superadmin ], User.roles.keys
  end

  test "the database refuses an unknown role" do
    assert_raises(ActiveRecord::StatementInvalid) do
      User.transaction(requires_new: true) { ActsAsTenant.without_tenant { users(:padel_customer).update_column(:role, "owner") } }
    end
  end

  test "public_name is the first name and the initial of the last name" do
    assert_equal "Luis P.", users(:padel_customer).public_name
    assert_equal "Gala", users(:padel_incomplete).public_name
  end


  # --- the email confirmation token ----------------------------------------------------------

  def token_for(user)
    in_tenant(user.account) { user.generate_token_for(:email_verification) }
  end

  def user_for_token(token, account: accounts(:padel))
    in_tenant(account) { User.find_by_token_for(:email_verification, token) }
  end

  test "the confirmation token finds its user" do
    user = users(:padel_unverified)
    assert_equal user, user_for_token(token_for(user))
  end

  test "the token stops working once it has been used" do
    user = users(:padel_unverified)
    token = token_for(user)

    in_tenant(user.account) { assert user.verify_email! }

    assert_nil user_for_token(token), "a used link cannot be replayed"
    in_tenant(user.account) { assert_not user.reload.verify_email!, "verifying twice does nothing" }
  end

  test "the token expires after two days" do
    user = users(:padel_unverified)
    token = token_for(user)

    travel(2.days - 1.minute) { assert_equal user, user_for_token(token) }
    travel(2.days + 1.minute) { assert_nil user_for_token(token) }
  end

  test "the token is useless for another business, another user, or if tampered with" do
    una = users(:padel_unverified)
    token = token_for(una)

    assert_nil user_for_token(token, account: accounts(:barber)), "tenant-scoped"
    assert_nil user_for_token(token + "x")
    assert_nil user_for_token("")
    assert_not_equal token, token_for(users(:padel_incomplete)), "each user gets their own"
    assert_nil user_for_token(token_for(users(:barber_owner)), account: accounts(:padel))
  end

  test "the token dies if the email address changes" do
    user = users(:padel_unverified)
    token = token_for(user)

    in_tenant(user.account) { user.update!(email_address: "other@example.com") }

    assert_nil user_for_token(token)
  end

  test "the token does not reveal the address" do
    payload = Base64.decode64(token_for(users(:padel_unverified)).split("--").first)

    assert_includes payload, "email_verification", "decoded the payload"
    assert_not_includes payload, "una@example.com"
  end
end
