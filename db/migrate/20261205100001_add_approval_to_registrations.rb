# Registrations are requests that a manager approves. Statuses become:
#   pending    the player asked for spot(s); holds nothing until approved
#   confirmed  a manager approved it; the spots are held
#   rejected   a manager declined it
#   cancelled  withdrawn by the player, removed by a manager, or the event was cancelled
# "Waitlist" is not a status: a pending request is on the waitlist while the event is full.
class AddApprovalToRegistrations < ActiveRecord::Migration[8.1]
  def up
    add_column :registrations, :decided_at, :datetime
    add_reference :registrations, :decided_by, foreign_key: { to_table: :users }
    add_column :registrations, :decision_note, :text

    execute "UPDATE registrations SET status = 'pending' WHERE status = 'waitlisted'"
    change_column_default :registrations, :status, from: "confirmed", to: "pending"
    add_check_constraint :registrations, "status IN ('pending', 'confirmed', 'rejected', 'cancelled')",
                         name: "registrations_status_allowed"

    # One live request per person per event; rejected and cancelled ones are history.
    remove_index :registrations, name: "index_registrations_one_active_per_user_and_event"
    add_index :registrations, [ :event_id, :user_id ], unique: true, where: "status IN ('pending', 'confirmed')",
              name: "index_registrations_one_active_per_user_and_event"

    add_foreign_key :registrations, :users, column: [ :account_id, :decided_by_id ], primary_key: [ :account_id, :id ],
                    name: "fk_registrations_decided_by_same_account"
  end

  def down
    remove_foreign_key :registrations, name: "fk_registrations_decided_by_same_account"
    remove_index :registrations, name: "index_registrations_one_active_per_user_and_event"
    add_index :registrations, [ :event_id, :user_id ], unique: true, where: "status <> 'cancelled'",
              name: "index_registrations_one_active_per_user_and_event"
    remove_check_constraint :registrations, name: "registrations_status_allowed"
    change_column_default :registrations, :status, from: "pending", to: "confirmed"
    remove_column :registrations, :decision_note
    remove_reference :registrations, :decided_by
    remove_column :registrations, :decided_at
  end
end
