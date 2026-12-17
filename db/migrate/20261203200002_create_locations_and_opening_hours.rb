class CreateLocationsAndOpeningHours < ActiveRecord::Migration[8.1]
  def change
    create_table :locations do |t|
      t.references :account, null: false, foreign_key: true
      t.string :name, null: false
      t.string :address

      t.timestamps
    end
    add_index :locations, [ :account_id, :name ], unique: true
    # Target for composite foreign keys: lets child tables prove they share the parent's account.
    add_index :locations, [ :account_id, :id ], unique: true

    create_table :opening_hours do |t|
      t.references :account, null: false, foreign_key: true
      t.references :location, null: false, foreign_key: true
      t.integer :weekday, null: false # 0 = Sunday ... 6 = Saturday (Ruby's wday)
      t.time :opens_at, null: false
      t.time :closes_at, null: false

      t.timestamps
    end
    add_index :opening_hours, [ :location_id, :weekday, :opens_at ], unique: true
    add_check_constraint :opening_hours, "weekday BETWEEN 0 AND 6", name: "opening_hours_weekday_range"
    add_check_constraint :opening_hours, "closes_at > opens_at", name: "opening_hours_closes_after_opens"
    add_foreign_key :opening_hours, :locations, column: [ :account_id, :location_id ], primary_key: [ :account_id, :id ],
                    name: "fk_opening_hours_location_same_account"
  end
end
