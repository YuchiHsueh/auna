# Something that can be reserved on an hourly grid: a court, a seat, a table.
class Unit < ApplicationRecord
  acts_as_tenant :account

  belongs_to :location
  belongs_to :unit_type
  has_many :allocations, dependent: :restrict_with_error

  # Left blank, a new unit inherits capacity and slot length from its unit type.
  attribute :capacity, :integer, default: nil
  attribute :slot_minutes, :integer, default: nil

  before_validation :apply_unit_type_defaults, on: :create

  validates :name, presence: true, uniqueness: { scope: :location_id }
  validates :capacity, numericality: { only_integer: true, greater_than: 0 }
  validates :slot_minutes, inclusion: { in: UnitType::SLOT_MINUTES }

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :name) }

  private
    def apply_unit_type_defaults
      return unless unit_type
      self.capacity ||= unit_type.default_capacity
      self.slot_minutes ||= unit_type.slot_minutes
    end
end
