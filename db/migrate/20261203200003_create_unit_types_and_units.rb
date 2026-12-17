class CreateUnitTypesAndUnits < ActiveRecord::Migration[8.1]
  def change
    # Per-business vocabulary: "Padel court", "Tennis court", "Wheel", "Chair"...
    create_table :unit_types do |t|
      t.references :account, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :default_capacity, null: false, default: 1 # people per unit (padel court = 4, seat = 1)
      t.integer :slot_minutes, null: false, default: 60

      t.timestamps
    end
    add_index :unit_types, [ :account_id, :name ], unique: true
    add_index :unit_types, [ :account_id, :id ], unique: true
    add_check_constraint :unit_types, "default_capacity > 0", name: "unit_types_capacity_positive"
    add_check_constraint :unit_types, "slot_minutes IN (30, 60, 120)", name: "unit_types_slot_minutes_allowed"

    # A bookable thing on an hourly grid: a court, a seat, a table.
    create_table :units do |t|
      t.references :account, null: false, foreign_key: true
      t.references :location, null: false, foreign_key: true
      t.references :unit_type, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :capacity, null: false, default: 1
      t.integer :slot_minutes, null: false, default: 60
      t.integer :position, null: false, default: 0
      t.boolean :active, null: false, default: true
      t.jsonb :details, null: false, default: {} # indoor/outdoor, surface, ...

      t.timestamps
    end
    add_index :units, [ :location_id, :name ], unique: true
    add_index :units, [ :account_id, :id ], unique: true
    add_check_constraint :units, "capacity > 0", name: "units_capacity_positive"
    add_check_constraint :units, "slot_minutes IN (30, 60, 120)", name: "units_slot_minutes_allowed"
    add_foreign_key :units, :locations, column: [ :account_id, :location_id ], primary_key: [ :account_id, :id ],
                    name: "fk_units_location_same_account"
    add_foreign_key :units, :unit_types, column: [ :account_id, :unit_type_id ], primary_key: [ :account_id, :id ],
                    name: "fk_units_unit_type_same_account"
  end
end
