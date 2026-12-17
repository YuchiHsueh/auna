class CreateRegistrations < ActiveRecord::Migration[8.1]
  def change
    create_table :registrations do |t|
      t.references :account, null: false, foreign_key: true
      t.references :event, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true

      t.string :status, null: false, default: "confirmed" # confirmed | waitlisted | cancelled
      t.integer :spots, null: false, default: 1
      t.datetime :cancelled_at

      t.timestamps
    end

    add_check_constraint :registrations, "spots > 0", name: "registrations_spots_positive"
    # One active registration per person per event. Cancelled ones stay as history.
    add_index :registrations, [ :event_id, :user_id ], unique: true, where: "status <> 'cancelled'",
              name: "index_registrations_one_active_per_user_and_event"
    # FIFO order for waitlist promotion.
    add_index :registrations, [ :event_id, :status, :created_at ]
    add_foreign_key :registrations, :events, column: [ :account_id, :event_id ], primary_key: [ :account_id, :id ],
                    name: "fk_registrations_event_same_account"
    add_foreign_key :registrations, :users, column: [ :account_id, :user_id ], primary_key: [ :account_id, :id ],
                    name: "fk_registrations_user_same_account"
  end
end
