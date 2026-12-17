class CreateEvents < ActiveRecord::Migration[8.1]
  def change
    # Composite-FK target for users (the users table predates this migration).
    add_index :users, [ :account_id, :id ], unique: true

    create_table :events do |t|
      t.references :account, null: false, foreign_key: true
      t.references :location, null: false, foreign_key: true
      t.references :host, foreign_key: { to_table: :users }       # instructor / organizer
      t.references :created_by, foreign_key: { to_table: :users }

      t.string :kind, null: false, default: "open_play" # open_play | tournament | special_class
      t.string :status, null: false, default: "draft"   # draft | published | cancelled
      t.string :title, null: false
      t.text :description

      t.datetime :starts_at, null: false
      t.datetime :ends_at, null: false
      t.integer :capacity_override # nil = derive from the units the event locks
      t.datetime :registration_opens_at
      t.datetime :registration_closes_at
      t.datetime :cancel_until
      t.datetime :published_at
      t.datetime :cancelled_at

      t.timestamps
    end
    add_index :events, [ :account_id, :id ], unique: true
    add_index :events, [ :account_id, :starts_at ]
    add_index :events, [ :location_id, :starts_at ]
    add_check_constraint :events, "ends_at > starts_at", name: "events_ends_after_starts"
    add_check_constraint :events, "capacity_override IS NULL OR capacity_override >= 0", name: "events_capacity_override_non_negative"
    add_foreign_key :events, :locations, column: [ :account_id, :location_id ], primary_key: [ :account_id, :id ],
                    name: "fk_events_location_same_account"
    add_foreign_key :events, :users, column: [ :account_id, :host_id ], primary_key: [ :account_id, :id ],
                    name: "fk_events_host_same_account"
    add_foreign_key :events, :users, column: [ :account_id, :created_by_id ], primary_key: [ :account_id, :id ],
                    name: "fk_events_created_by_same_account"
  end
end
