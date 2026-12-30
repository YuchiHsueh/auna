# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_12_17_110001) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "btree_gist"
  enable_extension "pg_catalog.plpgsql"

  create_table "accounts", force: :cascade do |t|
    t.string "name", null: false
    t.string "subdomain", null: false
    t.string "time_zone", default: "UTC", null: false
    t.string "locale", default: "es", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "send_approval_emails", default: true, null: false
    t.index ["subdomain"], name: "index_accounts_on_subdomain", unique: true
  end

  create_table "allocations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "unit_id", null: false
    t.bigint "event_id"
    t.bigint "user_id"
    t.string "kind", default: "event", null: false
    t.string "state", default: "planned", null: false
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_allocations_on_account_id"
    t.index ["event_id"], name: "index_allocations_on_event_id"
    t.index ["unit_id", "starts_at"], name: "index_allocations_on_unit_id_and_starts_at"
    t.index ["unit_id"], name: "index_allocations_on_unit_id"
    t.index ["user_id"], name: "index_allocations_on_user_id"
    t.check_constraint "ends_at > starts_at", name: "allocations_ends_after_starts"
    t.check_constraint "kind::text <> 'event'::text OR event_id IS NOT NULL", name: "allocations_event_kind_has_event"
    t.check_constraint "kind::text <> 'rental'::text OR user_id IS NOT NULL", name: "allocations_rental_has_user"
    t.exclusion_constraint "unit_id WITH =, tstzrange(starts_at, ends_at, '[)'::text) WITH &&", where: "(state)::text = 'locked'::text", using: :gist, name: "allocations_no_overlap_when_locked"
  end

  create_table "events", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "location_id", null: false
    t.bigint "host_id"
    t.bigint "created_by_id"
    t.string "kind", default: "open_play", null: false
    t.string "status", default: "draft", null: false
    t.string "title", null: false
    t.text "description"
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.integer "capacity_override"
    t.datetime "registration_opens_at"
    t.datetime "registration_closes_at"
    t.datetime "published_at"
    t.datetime "cancelled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "id"], name: "index_events_on_account_id_and_id", unique: true
    t.index ["account_id", "starts_at"], name: "index_events_on_account_id_and_starts_at"
    t.index ["account_id"], name: "index_events_on_account_id"
    t.index ["created_by_id"], name: "index_events_on_created_by_id"
    t.index ["host_id"], name: "index_events_on_host_id"
    t.index ["location_id", "starts_at"], name: "index_events_on_location_id_and_starts_at"
    t.index ["location_id"], name: "index_events_on_location_id"
    t.check_constraint "capacity_override IS NULL OR capacity_override >= 0", name: "events_capacity_override_non_negative"
    t.check_constraint "ends_at > starts_at", name: "events_ends_after_starts"
  end

  create_table "identities", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.string "provider", null: false
    t.string "uid", null: false
    t.string "email"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "provider", "uid"], name: "index_identities_on_account_id_and_provider_and_uid", unique: true
    t.index ["account_id"], name: "index_identities_on_account_id"
    t.index ["user_id"], name: "index_identities_on_user_id"
  end

  create_table "locations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "address"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "id"], name: "index_locations_on_account_id_and_id", unique: true
    t.index ["account_id", "name"], name: "index_locations_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_locations_on_account_id"
  end

  create_table "opening_hours", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "location_id", null: false
    t.integer "weekday", null: false
    t.time "opens_at", null: false
    t.time "closes_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_opening_hours_on_account_id"
    t.index ["location_id", "weekday", "opens_at"], name: "index_opening_hours_on_location_id_and_weekday_and_opens_at", unique: true
    t.index ["location_id"], name: "index_opening_hours_on_location_id"
    t.check_constraint "closes_at > opens_at", name: "opening_hours_closes_after_opens"
    t.check_constraint "weekday >= 0 AND weekday <= 6", name: "opening_hours_weekday_range"
  end

  create_table "registrations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "event_id", null: false
    t.bigint "user_id", null: false
    t.string "status", default: "pending", null: false
    t.integer "spots", default: 1, null: false
    t.datetime "cancelled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "decided_at"
    t.bigint "decided_by_id"
    t.text "decision_note"
    t.index ["account_id"], name: "index_registrations_on_account_id"
    t.index ["decided_by_id"], name: "index_registrations_on_decided_by_id"
    t.index ["event_id", "status", "created_at"], name: "index_registrations_on_event_id_and_status_and_created_at"
    t.index ["event_id", "user_id"], name: "index_registrations_one_active_per_user_and_event", unique: true, where: "((status)::text = ANY ((ARRAY['pending'::character varying, 'confirmed'::character varying])::text[]))"
    t.index ["event_id"], name: "index_registrations_on_event_id"
    t.index ["user_id"], name: "index_registrations_on_user_id"
    t.check_constraint "spots > 0", name: "registrations_spots_positive"
    t.check_constraint "status::text = ANY (ARRAY['pending'::character varying, 'confirmed'::character varying, 'rejected'::character varying, 'cancelled'::character varying]::text[])", name: "registrations_status_allowed"
  end

  create_table "sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id"], name: "index_sessions_on_user_id"
  end

  create_table "unit_types", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "default_capacity", default: 1, null: false
    t.integer "slot_minutes", default: 60, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "id"], name: "index_unit_types_on_account_id_and_id", unique: true
    t.index ["account_id", "name"], name: "index_unit_types_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_unit_types_on_account_id"
    t.check_constraint "default_capacity > 0", name: "unit_types_capacity_positive"
    t.check_constraint "slot_minutes = ANY (ARRAY[30, 60, 120])", name: "unit_types_slot_minutes_allowed"
  end

  create_table "units", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "location_id", null: false
    t.bigint "unit_type_id", null: false
    t.string "name", null: false
    t.integer "capacity", default: 1, null: false
    t.integer "slot_minutes", default: 60, null: false
    t.integer "position", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.jsonb "details", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "id"], name: "index_units_on_account_id_and_id", unique: true
    t.index ["account_id"], name: "index_units_on_account_id"
    t.index ["location_id", "name"], name: "index_units_on_location_id_and_name", unique: true
    t.index ["location_id"], name: "index_units_on_location_id"
    t.index ["unit_type_id"], name: "index_units_on_unit_type_id"
    t.check_constraint "capacity > 0", name: "units_capacity_positive"
    t.check_constraint "slot_minutes = ANY (ARRAY[30, 60, 120])", name: "units_slot_minutes_allowed"
  end

  create_table "users", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "first_name", null: false
    t.string "email_address", null: false
    t.string "password_digest", null: false
    t.string "role", default: "customer", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "last_name"
    t.string "phone"
    t.string "dni"
    t.datetime "email_verified_at"
    t.index ["account_id", "dni"], name: "index_users_on_account_id_and_dni"
    t.index ["account_id", "email_address"], name: "index_users_on_account_id_and_email_address", unique: true
    t.index ["account_id", "id"], name: "index_users_on_account_id_and_id", unique: true
    t.index ["account_id"], name: "index_users_on_account_id"
    t.check_constraint "role::text = ANY (ARRAY['superadmin'::character varying, 'admin'::character varying, 'operator'::character varying, 'customer'::character varying]::text[])", name: "users_role_allowed"
  end

  add_foreign_key "allocations", "accounts"
  add_foreign_key "allocations", "events", column: ["account_id", "event_id"], primary_key: ["account_id", "id"], name: "fk_allocations_event_same_account", on_delete: :cascade
  add_foreign_key "allocations", "events", on_delete: :cascade
  add_foreign_key "allocations", "units"
  add_foreign_key "allocations", "units", column: ["account_id", "unit_id"], primary_key: ["account_id", "id"], name: "fk_allocations_unit_same_account"
  add_foreign_key "allocations", "users"
  add_foreign_key "allocations", "users", column: ["account_id", "user_id"], primary_key: ["account_id", "id"], name: "fk_allocations_user_same_account"
  add_foreign_key "events", "accounts"
  add_foreign_key "events", "locations"
  add_foreign_key "events", "locations", column: ["account_id", "location_id"], primary_key: ["account_id", "id"], name: "fk_events_location_same_account"
  add_foreign_key "events", "users", column: "created_by_id"
  add_foreign_key "events", "users", column: "host_id"
  add_foreign_key "events", "users", column: ["account_id", "created_by_id"], primary_key: ["account_id", "id"], name: "fk_events_created_by_same_account"
  add_foreign_key "events", "users", column: ["account_id", "host_id"], primary_key: ["account_id", "id"], name: "fk_events_host_same_account"
  add_foreign_key "identities", "accounts"
  add_foreign_key "identities", "users"
  add_foreign_key "identities", "users", column: ["account_id", "user_id"], primary_key: ["account_id", "id"], name: "fk_identities_user_same_account"
  add_foreign_key "locations", "accounts"
  add_foreign_key "opening_hours", "accounts"
  add_foreign_key "opening_hours", "locations"
  add_foreign_key "opening_hours", "locations", column: ["account_id", "location_id"], primary_key: ["account_id", "id"], name: "fk_opening_hours_location_same_account"
  add_foreign_key "registrations", "accounts"
  add_foreign_key "registrations", "events"
  add_foreign_key "registrations", "events", column: ["account_id", "event_id"], primary_key: ["account_id", "id"], name: "fk_registrations_event_same_account"
  add_foreign_key "registrations", "users"
  add_foreign_key "registrations", "users", column: "decided_by_id"
  add_foreign_key "registrations", "users", column: ["account_id", "decided_by_id"], primary_key: ["account_id", "id"], name: "fk_registrations_decided_by_same_account"
  add_foreign_key "registrations", "users", column: ["account_id", "user_id"], primary_key: ["account_id", "id"], name: "fk_registrations_user_same_account"
  add_foreign_key "sessions", "users"
  add_foreign_key "unit_types", "accounts"
  add_foreign_key "units", "accounts"
  add_foreign_key "units", "locations"
  add_foreign_key "units", "locations", column: ["account_id", "location_id"], primary_key: ["account_id", "id"], name: "fk_units_location_same_account"
  add_foreign_key "units", "unit_types"
  add_foreign_key "units", "unit_types", column: ["account_id", "unit_type_id"], primary_key: ["account_id", "id"], name: "fk_units_unit_type_same_account"
  add_foreign_key "users", "accounts"
end
