class CreateUsers < ActiveRecord::Migration[8.1]
  def change
    create_table :users do |t|
      t.references :account, null: false, foreign_key: true
      t.string :name, null: false
      t.string :email_address, null: false
      t.string :password_digest, null: false
      t.string :role, null: false, default: "customer"

      t.timestamps
    end
    # Emails are unique per business, not globally: the same person can have
    # separate logins at different businesses.
    add_index :users, [ :account_id, :email_address ], unique: true
  end
end
