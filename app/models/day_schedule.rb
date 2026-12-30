# One day of the schedule, unit by unit: which hours each unit is open and what occupies it.
# Built for the current business, in its time zone (set for the request).
#
# The day is cut into STEP-minute columns. A location's grid runs from its opening to its
# closing time that weekday, widened to whole hours and to cover anything scheduled outside
# opening hours, so nothing is ever hidden.
class DaySchedule
  STEP = 30

  Section = Struct.new(:location, :first_minute, :last_minute, :rows, keyword_init: true) do
    def columns = (last_minute - first_minute) / STEP
    def hours = (first_minute / 60...last_minute / 60).to_a
  end
  Row = Struct.new(:unit, :closed_columns, :blocks, keyword_init: true)
  # first/last are 1-based grid columns of the unit's row; last is exclusive.
  Block = Struct.new(:allocation, :event, :first, :last, :confirmed, :pending, :capacity, keyword_init: true) do
    def draft? = allocation.planned?
  end

  attr_reader :date, :sections

  # Drafts only plan units without locking them. Managers see them (dashed); everyone else
  # sees only what is really taken.
  def initialize(date:, include_drafts: false)
    @date = date
    @day_start = date.in_time_zone
    @day_end = date.next_day.in_time_zone
    @include_drafts = include_drafts
    @sections = build_sections
  end

  def empty? = sections.empty?

  private
    def build_sections
      units = Unit.active.ordered.includes(:location, :unit_type).to_a
      return [] if units.empty?

      allocations = load_allocations(units)
      stats = load_registration_stats(allocations.filter_map(&:event_id).uniq)

      units.group_by(&:location).sort_by { |location, _| location.name }.map do |location, location_units|
        build_section(location, location_units, allocations, stats)
      end
    end

    def load_allocations(units)
      scope = Allocation.where(unit_id: units.map(&:id)).overlapping(@day_start, @day_end).includes(:event, :user)
      scope = scope.locked unless @include_drafts
      scope.order(:starts_at).to_a.select { |allocation| allocation.locked? || allocation.event&.draft? }
    end

    def load_registration_stats(event_ids)
      spots = Registration.confirmed.where(event_id: event_ids).group(:event_id).sum(:spots)
      pending = Registration.pending.where(event_id: event_ids).group(:event_id).count
      { spots: spots, pending: pending }
    end

    def build_section(location, units, allocations, stats)
      hours = location.opening_hours.for_weekday(@date.wday).to_a
      by_unit = allocations.group_by(&:unit_id)

      minutes = hours.flat_map { |h| [ h.opens_minute, h.closes_minute ] }
      units.each do |unit|
        (by_unit[unit.id] || []).each { |allocation| minutes.push(*clamped_minutes(allocation)) }
      end

      first = (minutes.min || 0) / 60 * 60
      last = ((minutes.max || 0) + 59) / 60 * 60
      rows = units.map { |unit| build_row(unit, hours, by_unit[unit.id] || [], first, last, stats) }

      Section.new(location: location, first_minute: first, last_minute: last, rows: rows)
    end

    def build_row(unit, hours, allocations, first, last, stats)
      columns = (last - first) / STEP
      closed = (1..columns).reject do |column|
        start = first + (column - 1) * STEP
        hours.any? { |h| start >= h.opens_minute && start + STEP <= h.closes_minute }
      end

      blocks = allocations.map do |allocation|
        from, to = clamped_minutes(allocation)
        event = allocation.event
        Block.new(allocation: allocation, event: event,
                  first: (from - first) / STEP + 1, last: (to - first) / STEP + 1,
                  confirmed: stats[:spots].fetch(allocation.event_id, 0),
                  pending: stats[:pending].fetch(allocation.event_id, 0),
                  capacity: event&.capacity)
      end

      Row.new(unit: unit, closed_columns: closed, blocks: blocks)
    end

    # The part of an allocation that falls on this day, as minutes since local midnight.
    def clamped_minutes(allocation)
      from = [ allocation.starts_at, @day_start ].max
      to = [ allocation.ends_at, @day_end ].min
      [ ((from - @day_start) / 60).round, ((to - @day_start) / 60).round ]
    end
end
