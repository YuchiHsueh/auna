# Weekly opening range of a location. Several ranges per weekday are allowed (split shifts).
class OpeningHour < ApplicationRecord
  acts_as_tenant :account

  belongs_to :location

  validates :weekday, inclusion: { in: 0..6 }
  validates :opens_at, :closes_at, presence: true
  validate :closes_after_opens

  scope :for_weekday, ->(wday) { where(weekday: wday).order(:opens_at) }

  private
    def closes_after_opens
      errors.add(:closes_at, :greater_than, count: opens_at) if opens_at && closes_at && closes_at <= opens_at
    end
end
