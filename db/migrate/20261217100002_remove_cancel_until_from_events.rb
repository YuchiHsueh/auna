# Players can no longer cancel a confirmed spot themselves (the club does), so the
# "free cancellation until" deadline has no meaning.
class RemoveCancelUntilFromEvents < ActiveRecord::Migration[8.1]
  def change
    remove_column :events, :cancel_until, :timestamptz
  end
end
