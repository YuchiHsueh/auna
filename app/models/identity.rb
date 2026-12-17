# Links a user to an outside login (Google). Looked up by provider + uid, never by email.
class Identity < ApplicationRecord
  acts_as_tenant :account

  belongs_to :user

  validates :provider, :uid, presence: true
  validates :uid, uniqueness: { scope: %i[ account_id provider ] }
end
