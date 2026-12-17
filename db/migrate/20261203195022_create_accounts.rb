class CreateAccounts < ActiveRecord::Migration[8.1]
  def change
    create_table :accounts do |t|
      t.string :name, null: false
      t.string :subdomain, null: false
      t.string :time_zone, null: false, default: "UTC"
      t.string :locale, null: false, default: "es"

      t.timestamps
    end
    add_index :accounts, :subdomain, unique: true
  end
end
