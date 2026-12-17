# An allocation is a time range on one unit. While `state` is "locked" nobody else can
# take that unit in an overlapping range: the database enforces it.
#
#   kind: event       a published (or planned) event uses the unit
#         rental      a customer rents the unit privately for the hour(s)
#         maintenance the club closes the unit
#   state: planned    intended, e.g. an unpublished draft event; locks nothing
#          locked     the unit is held; may not overlap another locked allocation
class CreateAllocations < ActiveRecord::Migration[8.1]
  def change
    create_table :allocations do |t|
      t.references :account, null: false, foreign_key: true
      t.references :unit, null: false, foreign_key: true
      t.references :event, foreign_key: { on_delete: :cascade }
      t.references :user, foreign_key: true # who rented it (rentals only)

      t.string :kind, null: false, default: "event"
      t.string :state, null: false, default: "planned"
      t.datetime :starts_at, null: false
      t.datetime :ends_at, null: false
      t.string :note

      t.timestamps
    end

    add_index :allocations, [ :unit_id, :starts_at ]
    add_check_constraint :allocations, "ends_at > starts_at", name: "allocations_ends_after_starts"
    add_check_constraint :allocations, "kind <> 'event' OR event_id IS NOT NULL", name: "allocations_event_kind_has_event"
    add_check_constraint :allocations, "kind <> 'rental' OR user_id IS NOT NULL", name: "allocations_rental_has_user"

    # The lock: no two locked allocations may overlap on the same unit. Half-open ranges,
    # so back-to-back bookings (18:00-19:00 then 19:00-20:00) are fine.
    add_exclusion_constraint :allocations, "unit_id WITH =, tstzrange(starts_at, ends_at, '[)') WITH &&",
                             using: :gist, where: "state = 'locked'", name: "allocations_no_overlap_when_locked"

    add_foreign_key :allocations, :units, column: [ :account_id, :unit_id ], primary_key: [ :account_id, :id ],
                    name: "fk_allocations_unit_same_account"
    add_foreign_key :allocations, :events, column: [ :account_id, :event_id ], primary_key: [ :account_id, :id ],
                    name: "fk_allocations_event_same_account", on_delete: :cascade
    add_foreign_key :allocations, :users, column: [ :account_id, :user_id ], primary_key: [ :account_id, :id ],
                    name: "fk_allocations_user_same_account"
  end
end
