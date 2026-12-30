# Roles become superadmin / admin / operator / customer (was owner / admin / staff / customer).
class RenameUserRoles < ActiveRecord::Migration[8.1]
  def up
    execute "UPDATE users SET role = 'superadmin' WHERE role = 'owner'"
    execute "UPDATE users SET role = 'operator' WHERE role = 'staff'"
    add_check_constraint :users, "role IN ('superadmin', 'admin', 'operator', 'customer')", name: "users_role_allowed"
  end

  def down
    remove_check_constraint :users, name: "users_role_allowed"
    execute "UPDATE users SET role = 'owner' WHERE role = 'superadmin'"
    execute "UPDATE users SET role = 'staff' WHERE role = 'operator'"
  end
end
