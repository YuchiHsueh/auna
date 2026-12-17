# Registration collects first name, last name, phone and DNI. Google sign-in only provides
# names and a verified email, so last_name/phone/dni stay nullable at the database level and
# are required by the model when someone registers or completes their profile.
class AddProfileFieldsToUsers < ActiveRecord::Migration[8.1]
  def change
    rename_column :users, :name, :first_name
    add_column :users, :last_name, :string
    add_column :users, :phone, :string
    add_column :users, :dni, :string
    add_column :users, :email_verified_at, :datetime
    add_index :users, [ :account_id, :dni ]
  end
end
