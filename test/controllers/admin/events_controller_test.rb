require "test_helper"

class Admin::EventsControllerTest < ActionDispatch::IntegrationTest
  include ActionMailer::TestHelper

  setup do
    @padel = accounts(:padel)
    @owner = users(:padel_owner)
    @event = published_event([ units(:court_1), units(:court_2) ], title: "Friday open play")
    use_tenant(@padel)
  end

  test "customers and anonymous visitors cannot see event rosters" do
    get admin_event_path(@event)
    assert_redirected_to new_session_path

    sign_in_via_form(users(:padel_customer))
    get admin_events_path
    assert_redirected_to root_path
    get admin_event_path(@event)
    assert_redirected_to root_path
  end

  test "the list shows upcoming events with their counts" do
    approved_spot(@event, users(:padel_customer))
    request_spot(@event, users(:padel_shared))
    sign_in_via_form(@owner)

    get admin_events_path

    assert_response :success
    assert_select "li", text: /Friday open play.*1 confirmado.*1 pendiente/m
  end

  test "an event's roster shows confirmed, pending and closed players with their data" do
    approved_spot(@event, users(:padel_customer))
    request_spot(@event, users(:padel_shared))
    declined = request_spot(@event, users(:padel_incomplete))
    in_tenant(@padel) { declined.reject!(by: @owner) }
    sign_in_via_form(@owner)

    get admin_event_path(@event)

    assert_response :success
    assert_select "h2", /Confirmados \(1\)/
    assert_select "h2", /Pendientes de aprobación \(1\)/
    assert_select "h2", /Rechazados y cancelados \(1\)/
    assert_select "dd", "10000002" # Luis's DNI
    assert_select "a[href=?]", "mailto:shared@example.com"
  end

  test "another business's event is not found" do
    foreign = published_event([ units(:chair_1) ], account: accounts(:barber))
    sign_in_via_form(@owner)

    get admin_event_path(foreign)

    assert_response :not_found
  end

  # --- creating --------------------------------------------------------------------------

  def event_params(**overrides)
    { kind: "open_play", title: "Saturday open play", description: "All levels", location_id: locations(:padel_main).id,
      starts_at: "2027-01-16T10:00", ends_at: "2027-01-16T12:00", planned_unit_ids: [ units(:court_1).id, units(:court_2).id ] }.merge(overrides)
  end

  def last_event
    Event.unscoped.order(:id).last
  end

  test "managers get a form with their own units; customers do not" do
    sign_in_via_form(@owner)
    get new_admin_event_path

    assert_response :success
    assert_select "input[type=checkbox][name=?]", "event[planned_unit_ids][]", count: 3 # 2 padel courts + tennis
    assert_select "label", text: /Chair 1/, count: 0 # another business's unit

    delete session_path
    sign_in_via_form(users(:padel_customer))
    get new_admin_event_path
    assert_redirected_to root_path
    assert_no_difference -> { Event.unscoped.count } do
      post admin_events_path, params: { event: event_params }
    end
  end

  test "saving a draft plans the units but locks nothing and accepts no requests" do
    sign_in_via_form(@owner)

    assert_difference -> { Event.unscoped.count }, 1 do
      post admin_events_path, params: { event: event_params, commit_action: "draft" }
    end

    event = last_event
    assert_redirected_to admin_event_path(event)
    assert event.draft?
    assert_equal @owner.id, event.created_by_id
    assert_equal accounts(:padel).id, event.account_id
    assert_equal [ [ "planned", units(:court_1).id ], [ "planned", units(:court_2).id ] ].sort,
                 Allocation.unscoped.where(event_id: event.id).pluck(:state, :unit_id).sort
    assert_equal 0, Allocation.unscoped.locked.count - Allocation.unscoped.locked.where.not(event_id: event.id).count

    get events_path
    assert_select "h2", text: "Saturday open play", count: 0
  end

  test "times are read in the business's time zone" do
    sign_in_via_form(@owner)
    post admin_events_path, params: { event: event_params, commit_action: "draft" }

    assert_equal Time.utc(2027, 1, 16, 16), last_event.starts_at.utc # 10:00 in Mexico City (UTC-6)
  end

  test "creating and publishing locks the units and opens the event to players" do
    sign_in_via_form(@owner)

    post admin_events_path, params: { event: event_params, commit_action: "publish" }

    event = last_event
    assert_redirected_to admin_event_path(event)
    follow_redirect!
    assert_select "#notice", /Evento publicado/
    assert event.published?
    assert_equal [ "locked", "locked" ], Allocation.unscoped.where(event_id: event.id).pluck(:state)

    get events_path
    assert_select "h2", "Saturday open play"
    assert_select "li", /8 lugares disponibles/
  end

  test "publishing fails when a unit is already taken, naming what is in the way; the draft is kept" do
    published_event([ units(:court_1) ], title: "Friday open play", from: 10, to: 12, day: 16)
    sign_in_via_form(@owner)

    post admin_events_path, params: { event: event_params, commit_action: "publish" }

    event = last_event
    assert_redirected_to admin_event_path(event)
    follow_redirect!
    assert_select "#alert", /Court 1 \(Friday open play/
    assert event.draft?
    assert_equal 0, Allocation.unscoped.where(event_id: event.id).locked.count
    assert_select "p[role=alert]", /Court 1/ # the draft page warns about the conflict too
  end

  test "a unit blocked by maintenance also blocks publishing" do
    in_tenant(@padel) { Allocation.create!(unit: units(:court_2), kind: :maintenance, state: :locked, starts_at: hour(11, day: 16), ends_at: hour(12, day: 16)) }
    sign_in_via_form(@owner)

    post admin_events_path, params: { event: event_params, commit_action: "publish" }
    follow_redirect!

    assert_select "#alert", /Court 2 \(Mantenimiento/
  end

  test "invalid forms are re-rendered with the errors and nothing is saved" do
    sign_in_via_form(@owner)

    assert_no_difference -> { Event.unscoped.count } do
      post admin_events_path, params: { event: event_params(title: "", planned_unit_ids: [ "" ]) }
      assert_response :unprocessable_entity
      assert_select "[role=alert] li", /Título/
      assert_select "[role=alert] li", /elige al menos una unidad/

      post admin_events_path, params: { event: event_params(starts_at: "2027-01-16T10:30", ends_at: "2027-01-16T12:00") }
      assert_response :unprocessable_entity
      assert_select "[role=alert] li", /Court 1: .*60 minutos/

      post admin_events_path, params: { event: event_params(starts_at: "2020-01-01T10:00", ends_at: "2020-01-01T12:00") }
      assert_response :unprocessable_entity
      assert_select "[role=alert] li", /pasado/

      post admin_events_path, params: { event: event_params(ends_at: "2027-01-16T09:00") }
      assert_response :unprocessable_entity
    end
  end

  test "another business's units, and units from a different location, are rejected" do
    in_tenant(@padel) { Location.create!(name: "Annex") }
    annex = Location.unscoped.find_by!(name: "Annex")
    sign_in_via_form(@owner)

    assert_no_difference -> { Event.unscoped.count } do
      post admin_events_path, params: { event: event_params(planned_unit_ids: [ units(:chair_1).id ]) }
      assert_response :unprocessable_entity
      assert_select "[role=alert] li", /no existe o no está activa/

      post admin_events_path, params: { event: event_params(location_id: annex.id) }
      assert_response :unprocessable_entity
      assert_select "[role=alert] li", /sede elegida/

      post admin_events_path, params: { event: event_params(location_id: locations(:barber_main).id) }
      assert_response :unprocessable_entity
    end
  end

  test "status, account and creator cannot be set from the form" do
    sign_in_via_form(@owner)

    post admin_events_path, params: { event: event_params.merge(status: "published", account_id: accounts(:barber).id, created_by_id: users(:barber_owner).id), commit_action: "draft" }

    event = last_event
    assert event.draft?
    assert_equal accounts(:padel).id, event.account_id
    assert_equal @owner.id, event.created_by_id
  end

  test "the host must be club staff" do
    sign_in_via_form(@owner)

    post admin_events_path, params: { event: event_params(host_id: users(:padel_customer).id) }
    assert_response :unprocessable_entity

    post admin_events_path, params: { event: event_params(host_id: @owner.id), commit_action: "draft" }
    assert_equal @owner.id, last_event.host_id
  end

  # --- editing ---------------------------------------------------------------------------

  test "a draft can be fully edited, including its units and times" do
    draft = draft_event([ units(:court_1) ], title: "Draft", from: 10, to: 12, day: 16)
    sign_in_via_form(@owner)

    get edit_admin_event_path(draft)
    assert_response :success
    assert_select "input[type=checkbox][checked][value=?]", units(:court_1).id.to_s

    patch admin_event_path(draft), params: { event: { title: "Renamed", starts_at: "2027-01-16T14:00", ends_at: "2027-01-16T15:00", planned_unit_ids: [ "", units(:court_2).id ] }, commit_action: "draft" }

    assert_redirected_to admin_event_path(draft)
    draft = Event.unscoped.find(draft.id)
    assert_equal "Renamed", draft.title
    assert_equal Time.utc(2027, 1, 16, 20), draft.starts_at.utc
    assert_equal [ units(:court_2).id ], Allocation.unscoped.where(event_id: draft.id).pluck(:unit_id)
  end

  test "a published event keeps its schedule, location and units; other fields can change" do
    event = published_event([ units(:court_1) ], title: "Friday open play", day: 14)
    sign_in_via_form(@owner)

    get edit_admin_event_path(event)
    assert_select "input[name=?][disabled]", "event[starts_at]"
    assert_select "button", text: "Guardar cambios"

    patch admin_event_path(event), params: { event: { title: "Friday open play (all levels)", capacity_override: "6",
                                                        starts_at: "2027-01-14T20:00", planned_unit_ids: [ units(:court_2).id ] } }

    assert_redirected_to admin_event_path(event)
    event = Event.unscoped.find(event.id)
    assert_equal "Friday open play (all levels)", event.title
    assert_equal 6, event.capacity_override
    assert_equal hour(18, day: 14).utc, event.starts_at.utc, "the schedule must not move"
    assert_equal [ units(:court_1).id ], Allocation.unscoped.where(event_id: event.id).pluck(:unit_id)
  end

  test "a cancelled event cannot be edited" do
    event = published_event([ units(:court_1) ], day: 14)
    in_tenant(@padel) { event.cancel! }
    sign_in_via_form(@owner)

    get edit_admin_event_path(event)

    assert_redirected_to admin_event_path(event)
  end

  # --- publishing, cancelling, deleting -----------------------------------------------------

  test "a draft is published from its page" do
    draft = draft_event([ units(:court_1) ], day: 14)
    sign_in_via_form(@owner)

    post publish_admin_event_path(draft)

    assert_redirected_to admin_event_path(draft)
    assert Event.unscoped.find(draft.id).published?
  end

  test "publishing a draft with no units asks for one" do
    draft = draft_event
    sign_in_via_form(@owner)

    post publish_admin_event_path(draft)

    assert_redirected_to edit_admin_event_path(draft)
    assert Event.unscoped.find(draft.id).draft?
  end

  test "cancelling frees the units, cancels registrations, emails the players and hides the event" do
    event = published_event([ units(:court_1) ], title: "Cancelled night", day: 14)
    pending = request_spot(event, users(:padel_customer))
    confirmed = approved_spot(event, users(:padel_shared))
    declined = request_spot(event, users(:padel_incomplete))
    in_tenant(@padel) { declined.reject!(by: @owner) }
    sign_in_via_form(@owner)

    assert_enqueued_emails 2 do
      post cancel_admin_event_path(event)
    end

    assert_redirected_to admin_event_path(event)
    follow_redirect!
    assert_select "#notice", /avisamos por correo a 2 personas/
    assert Event.unscoped.find(event.id).cancelled?
    assert_equal 0, Allocation.unscoped.where(event_id: event.id).count
    assert_equal %w[ cancelled cancelled rejected ], [ pending, confirmed, declined ].map { |r| Registration.unscoped.find(r.id).status }

    get events_path
    assert_select "h2", text: "Cancelled night", count: 0
    assert published_event([ units(:court_1) ], title: "Replacement", day: 14).published?, "the court is free again"
  end

  test "drafts are deleted, published events are not" do
    draft = draft_event([ units(:court_1) ])
    sign_in_via_form(@owner)

    assert_difference -> { Event.unscoped.count }, -1 do
      delete admin_event_path(draft)
    end
    assert_redirected_to admin_events_path
    assert_equal 0, Allocation.unscoped.where(event_id: draft.id).count

    assert_no_difference -> { Event.unscoped.count } do
      delete admin_event_path(@event)
    end
    assert_redirected_to admin_event_path(@event)
  end

  test "customers cannot publish, cancel or delete" do
    draft = draft_event([ units(:court_1) ], from: 10, to: 11)
    sign_in_via_form(users(:padel_customer))

    post publish_admin_event_path(draft)
    post cancel_admin_event_path(@event)
    delete admin_event_path(draft)

    assert Event.unscoped.find(draft.id).draft?
    assert Event.unscoped.find(@event.id).published?
  end

  test "another business's event cannot be edited, published, cancelled or deleted" do
    foreign = draft_event([ units(:chair_1) ], account: accounts(:barber))
    sign_in_via_form(@owner)

    get edit_admin_event_path(foreign)
    assert_response :not_found
    post publish_admin_event_path(foreign)
    assert_response :not_found
    post cancel_admin_event_path(foreign)
    assert_response :not_found
    delete admin_event_path(foreign)
    assert_response :not_found
    assert Event.unscoped.exists?(foreign.id)
  end

  test "the show page warns when a draft's units are already taken" do
    published_event([ units(:court_1) ], title: "Other event", day: 14)
    draft = draft_event([ units(:court_1) ], day: 14)
    sign_in_via_form(@owner)

    get admin_event_path(draft)

    assert_select "p[role=alert]", /Court 1/
    assert_select "button", text: "Publicar"
  end


  test "operators cannot create, publish or cancel events; admins can" do
    draft = draft_event([ units(:court_1) ], from: 10, to: 12, day: 14)
    sign_in_via_form(users(:padel_operator))

    get admin_events_path
    assert_redirected_to root_path
    get new_admin_event_path
    assert_redirected_to root_path
    assert_no_difference -> { Event.unscoped.count } do
      post admin_events_path, params: { event: event_params }
    end
    post publish_admin_event_path(draft)
    assert Event.unscoped.find(draft.id).draft?

    delete session_path
    sign_in_via_form(users(:padel_admin))
    post publish_admin_event_path(draft)
    assert Event.unscoped.find(draft.id).published?
  end

  test "operators can host an event" do
    sign_in_via_form(@owner)
    post admin_events_path, params: { event: event_params(host_id: users(:padel_operator).id), commit_action: "draft" }
    assert_equal users(:padel_operator).id, last_event.host_id
  end
end
