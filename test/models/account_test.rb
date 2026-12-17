require "test_helper"

class AccountTest < ActiveSupport::TestCase
  test "fixtures are valid" do
    assert accounts(:padel).valid?
    assert accounts(:barber).valid?
  end

  test "subdomain must be unique, well formed and not reserved" do
    assert_not Account.new(name: "X", subdomain: "padelclub").valid?
    assert_not Account.new(name: "X", subdomain: "www").valid?
    assert_not Account.new(name: "X", subdomain: "has space").valid?
    assert_not Account.new(name: "X", subdomain: "a").valid?
    assert Account.new(name: "X", subdomain: "my-club-2").valid?
  end

  test "subdomain is normalized" do
    assert_equal "newclub", Account.new(subdomain: "  NewClub ").subdomain
  end

  test "locale and time zone are validated" do
    assert_not Account.new(name: "X", subdomain: "xyz", locale: "fr").valid?
    assert_not Account.new(name: "X", subdomain: "xyz", time_zone: "Mars/Olympus").valid?
  end

  test "subdomain_from extracts only a single label under the base domain" do
    assert_equal "padelclub", Account.subdomain_from("padelclub.localhost")
    assert_equal "padelclub", Account.subdomain_from("PadelClub.localhost")
    assert_nil Account.subdomain_from("localhost")
    assert_nil Account.subdomain_from("a.b.localhost")
    assert_nil Account.subdomain_from("padelclub.evil.com")
    assert_nil Account.subdomain_from("evillocalhost")
  end

  test "url_options point at the account's own subdomain" do
    assert_equal "padelclub.localhost", accounts(:padel).url_options[:host]
  end
end
