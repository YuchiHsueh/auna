require "test_helper"

class Admin::DashboardsControllerTest < ActionDispatch::IntegrationTest
  setup do
    @padel = accounts(:padel)
    @owner = users(:padel_owner)
    use_tenant(@padel)
  end

  test "anonymous visitors are sent to sign in and customers are turned away" do
    get admin_dashboard_path
    assert_redirected_to new_session_path

    sign_in_via_form(users(:padel_customer))
    get admin_dashboard_path
    assert_redirected_to root_path
  end

  test "every team role can see it" do
    %i[ padel_owner padel_admin padel_operator ].each do |fixture|
      sign_in_via_form(users(fixture))
      get admin_dashboard_path(date: "2027-01-12")
      assert_response :success, fixture
      delete session_path
    end
  end

  test "it shows each active unit of the business and none of another's" do
    in_tenant(@padel) { units(:court_2).update!(active: false) }
    sign_in_via_form(@owner)

    get admin_dashboard_path(date: "2027-01-12")

    assert_select "span", text: "Court 1"
    assert_select "span", text: "Tennis 1"
    assert_select "span", text: "Court 2", count: 0
    assert_select "span", text: "Chair 1", count: 0
  end

  test "events appear on the units they lock, with their spots and pending requests" do
    event = published_event([ units(:court_1), units(:court_2) ], title: "Friday open play", from: 18, to: 20)
    approved_spot(event, users(:padel_customer), spots: 2)
    request_spot(event, users(:padel_shared))
    sign_in_via_form(@owner)

    get admin_dashboard_path(date: "2027-01-12")

    assert_select "a[href=?]", admin_event_path(event), count: 2 # once per unit
    assert_select "a[href=?]", admin_event_path(event) do |links|
      assert_match "Friday open play", links.first.text
      assert_match "18:00–20:00", links.first.text
      assert_match "2/8 lugares", links.first.text
      assert_match "1 pendiente", links.first.text
    end
  end

  test "an event is placed on the right columns of the grid" do
    published_event([ units(:court_1) ], from: 18, to: 20)
    sign_in_via_form(@owner)

    get admin_dashboard_path(date: "2027-01-12")

    # Opens 08:00, so the 18:00 half hour is column 21 (+1 for the unit-name column) and the
    # block ends 4 columns later.
    assert_select "a[style*=?]", "grid-column: 22 / 26"
  end

  test "the day shown is chosen by date, defaulting to today, and tolerates garbage" do
    published_event([ units(:court_1) ], title: "Tuesday event")
    sign_in_via_form(@owner)

    get admin_dashboard_path(date: "2027-01-12")
    assert_select "a", text: /Tuesday event/
    get admin_dashboard_path(date: "2027-01-13")
    assert_select "a", text: /Tuesday event/, count: 0

    get admin_dashboard_path(date: "not-a-date")
    assert_response :success
    get admin_dashboard_path
    assert_response :success
    assert_select "a[href=?]", admin_dashboard_path(date: Time.zone.today.next_day.iso8601)
  end

  test "drafts show dashed to managers only, and cancelled events vanish" do
    draft = draft_event([ units(:court_1) ], title: "Maybe event", from: 10, to: 12)
    cancelled = published_event([ units(:court_2) ], title: "Gone event", from: 10, to: 12)
    in_tenant(@padel) { cancelled.cancel! }

    sign_in_via_form(@owner)
    get admin_dashboard_path(date: "2027-01-12")
    assert_select "a", text: /Maybe event.*Borrador/m
    assert_select "a", text: /Gone event/, count: 0

    delete session_path
    sign_in_via_form(users(:padel_operator))
    get admin_dashboard_path(date: "2027-01-12")
    assert_select "a", text: /Maybe event/, count: 0
  end

  test "operators are linked to the public event page, managers to the admin one" do
    event = published_event([ units(:court_1) ])

    sign_in_via_form(users(:padel_operator))
    get admin_dashboard_path(date: "2027-01-12")
    assert_select "a[href=?]", event_path(event)

    delete session_path
    sign_in_via_form(@owner)
    get admin_dashboard_path(date: "2027-01-12")
    assert_select "a[href=?]", admin_event_path(event)
  end

  test "closed hours are shaded and the grid follows the opening hours" do
    sign_in_via_form(@owner)
    get admin_dashboard_path(date: "2027-01-12")

    assert_select "div", text: "08:00"
    assert_select "div", text: "21:00"
    assert_select "div", text: "22:00", count: 0 # closes at 22:00: last column ends there
  end

  test "something scheduled outside opening hours still shows, and widens the grid" do
    in_tenant(@padel) do
      OpeningHour.where(location: locations(:padel_main)).update_all(opens_at: "10:00", closes_at: "12:00")
      Allocation.create!(unit: units(:court_1), kind: :maintenance, state: :locked,
                         starts_at: hour(7), ends_at: hour(9))
    end
    sign_in_via_form(@owner)

    get admin_dashboard_path(date: "2027-01-12")

    assert_select "div", text: "07:00"
    assert_select "div", text: /Mantenimiento/
  end

  test "a location closed all day with nothing scheduled says so" do
    in_tenant(@padel) { OpeningHour.where(location: locations(:padel_main)).delete_all }
    sign_in_via_form(@owner)

    get admin_dashboard_path(date: "2027-01-12")

    assert_select "p", /Sin horario de atención/
  end

  test "the navigation shows the schedule to the team and not to customers" do
    sign_in_via_form(users(:padel_operator))
    get root_path
    assert_select "header a[href=?]", admin_dashboard_path
    assert_select "header a[href=?]", admin_events_path, count: 0
    assert_select "header a[href=?]", admin_units_path, count: 0

    delete session_path
    sign_in_via_form(users(:padel_admin))
    get root_path
    assert_select "header a[href=?]", admin_events_path

    delete session_path
    sign_in_via_form(users(:padel_customer))
    get root_path
    assert_select "header a[href=?]", admin_dashboard_path, count: 0
  end
end
