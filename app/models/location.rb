# A physical site of a business (a club, a studio, a shop).
class Location < ApplicationRecord
  acts_as_tenant :account

  has_many :units, dependent: :restrict_with_error
  has_many :opening_hours, dependent: :destroy
  has_many :events, dependent: :restrict_with_error

  validates :name, presence: true, uniqueness: { scope: :account_id }
end
