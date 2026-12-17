# A time range on one unit. While locked, no other locked allocation may overlap it:
# validated here for friendly errors, and enforced by a PostgreSQL exclusion constraint
# so it also holds under concurrent requests.
class Allocation < ApplicationRecord
  acts_as_tenant :account

  belongs_to :unit
  belongs_to :event, optional: true
  belongs_to :user, optional: true # who rented the unit (rentals)

  enum :kind, { event: "event", rental: "rental", maintenance: "maintenance" }, prefix: true
  enum :state, { planned: "planned", locked: "locked" }, default: :planned

  validates :starts_at, :ends_at, presence: true
  validates :event, presence: true, if: :kind_event?
  validates :user, presence: true, if: :kind_rental?
  validate :ends_after_starts
  validate :aligned_to_unit_grid
  validate :no_overlap_with_locked, if: :locked?

  scope :overlapping, ->(from, to) { where("allocations.starts_at < ? AND allocations.ends_at > ?", to, from) }
  scope :on_unit, ->(unit) { where(unit_id: unit) }

  # Other locked allocations that block this one from being locked.
  def conflicts
    return Allocation.none unless unit_id && starts_at && ends_at
    Allocation.locked.on_unit(unit_id).overlapping(starts_at, ends_at).where.not(id: id)
  end

  private
    def ends_after_starts
      errors.add(:ends_at, :greater_than, count: I18n.l(starts_at, format: :short)) if starts_at && ends_at && ends_at <= starts_at
    end

    # Start on a slot boundary (local time) and last a whole number of slots.
    # With 60-minute slots that means "on the hour", for 1h, 2h, 3h...
    def aligned_to_unit_grid
      return unless unit && starts_at && ends_at && account

      local = starts_at.in_time_zone(account.time_zone)
      minutes_since_midnight = local.hour * 60 + local.min
      duration_minutes = (ends_at - starts_at) / 60

      unless local.sec.zero? && (minutes_since_midnight % unit.slot_minutes).zero?
        errors.add(:starts_at, :not_on_grid, slot_minutes: unit.slot_minutes)
      end
      unless (duration_minutes % unit.slot_minutes).zero?
        errors.add(:ends_at, :not_on_grid, slot_minutes: unit.slot_minutes)
      end
    end

    def no_overlap_with_locked
      errors.add(:base, :unit_unavailable, unit: unit&.name) if conflicts.exists?
    end
end
