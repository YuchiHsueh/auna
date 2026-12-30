require "test_helper"

class DarkModeTest < ActionDispatch::IntegrationTest
  setup { use_tenant(accounts(:padel)) }

  test "every page picks its theme before first paint and offers a toggle" do
    get new_session_path

    assert_select "head script", /localStorage\.getItem\("theme"\)/
    assert_select "head script", /prefers-color-scheme: dark/
    assert_select "head meta[name=color-scheme][content='light dark']"
    assert_select "button[data-controller=theme][data-action='theme#toggle'][aria-pressed]" do
      assert_select ".sr-only", "Modo oscuro"
    end
  end

  test "the toggle is there when signed in and in English" do
    sign_in_via_form(users(:padel_customer))
    get locale_path("en")
    get events_path

    assert_select "button[data-controller=theme] .sr-only", "Dark mode"
  end

  test "the stylesheet mirrors the palette for dark mode" do
    css = Rails.root.join("app/assets/tailwind/application.css").read

    assert_match(/:root\[data-theme="dark"\]\s*\{/, css)
    assert_match(/color-scheme: dark/, css)
    # Page background (slate-50) and body text (slate-900) are swapped with slate-950 / slate-100.
    assert_match(/--color-slate-50: oklch\(12\.9%/, css)
    assert_match(/--color-slate-900: oklch\(96\.8%/, css)
    assert_match(/--color-white: oklch\(20\.8%/, css)
  end
end
