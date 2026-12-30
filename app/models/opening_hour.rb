# Weekly opening range of a location. Several ranges per weekday are allowed (split shifts).
class OpeningHour < ApplicationRecord
  acts_as_tenant :account

  belongs_to :location

  validates :weekday, inclusion: { in: 0..6 }
  validates :opens_at, :closes_at, presence: true
  validate :closes_after_opens

  scope :for_weekday, ->(wday) { where(weekday: wday).order(:opens_at) }

  # Minutes since local midnight. `opens_at` and `closes_at` are wall-clock times stored as
  # UTC on a dummy date, so Rails shifts them by the current time zone when it reads them;
  # going back through UTC recovers the wall-clock value.
  def opens_minute = minute_of_day(opens_at)
  def closes_minute = minute_of_day(closes_at)

  private
    def minute_of_day(time)
      time.utc.hour * 60 + time.utc.min
    end

    def closes_after_opens
      errors.add(:closes_at, :greater_than, count: opens_at) if opens_at && closes_at && closes_at <= opens_at
    end
end
