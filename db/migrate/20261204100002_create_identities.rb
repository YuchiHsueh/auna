# A login method linked to a user, e.g. a Google account. Scoped per business: the same
# Google account signing in at two businesses gets two separate users.
class CreateIdentities < ActiveRecord::Migration[8.1]
  def change
    create_table :identities do |t|
      t.references :account, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :provider, null: false
      t.string :uid, null: false
      t.string :email

      t.timestamps
    end

    add_index :identities, [ :account_id, :provider, :uid ], unique: true
    add_foreign_key :identities, :users, column: [ :account_id, :user_id ], primary_key: [ :account_id, :id ],
                    name: "fk_identities_user_same_account"
  end
end
