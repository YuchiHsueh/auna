# A business's own name for a kind of unit ("Padel court", "Wheel") and its defaults.
class UnitType < ApplicationRecord
  SLOT_MINUTES = [ 30, 60, 120 ].freeze

  acts_as_tenant :account

  has_many :units, dependent: :restrict_with_error

  validates :name, presence: true, uniqueness: { scope: :account_id }
  validates :default_capacity, numericality: { only_integer: true, greater_than: 0 }
  validates :slot_minutes, inclusion: { in: SLOT_MINUTES }
end
