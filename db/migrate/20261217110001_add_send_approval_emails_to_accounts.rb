# Business setting: email the player when an admin confirms their spot.
class AddSendApprovalEmailsToAccounts < ActiveRecord::Migration[8.1]
  def change
    add_column :accounts, :send_approval_emails, :boolean, null: false, default: true
  end
end
