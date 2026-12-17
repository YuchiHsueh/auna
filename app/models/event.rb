# Something people sign up for and that holds units for a time: open play, a tournament
# or a special class.
#
# Lifecycle:
#   draft      -> units are only *planned*; nothing is held yet.
#   published  -> planned allocations become locked (all or nothing). Overlaps are impossible.
#   cancelled  -> locks are released immediately; registrations are cancelled.
class Event < ApplicationRecord
  class UnitUnavailable < StandardError
    attr_reader :conflicts

    def initialize(conflicts = [])
      @conflicts = conflicts
      super("One or more units are already taken for that time")
    end
  end

  class NothingToPublish < StandardError; end
  class InvalidTransition < StandardError; end

  acts_as_tenant :account

  belongs_to :location
  belongs_to :host, class_name: "User", optional: true
  belongs_to :created_by, class_name: "User", optional: true
  has_many :allocations, dependent: :delete_all
  has_many :registrations, dependent: :destroy

  enum :kind, { open_play: "open_play", tournament: "tournament", special_class: "special_class" }, default: :open_play
  enum :status, { draft: "draft", published: "published", cancelled: "cancelled" }, default: :draft

  validates :title, presence: true
  validates :starts_at, :ends_at, presence: true
  validates :capacity_override, numericality: { only_integer: true, greater_than_or_equal_to: 0 }, allow_nil: true
  validate :ends_after_starts
  validate :starts_in_the_future, on: :create
  validate :registration_window_is_sane
  validate :host_is_staff
  validate :planned_units_are_usable, if: -> { draft? && !@planned_unit_ids.nil? }
  validate :schedule_frozen_once_published, on: :update

  # The units a draft is planned on. Setting it (from the admin form) replaces the draft's
  # planned allocations when the event is saved; nothing is locked until it is published.
  after_save :replan_units, if: -> { draft? && !@planned_unit_ids.nil? }

  def planned_unit_ids
    @planned_unit_ids || allocations.pluck(:unit_id).uniq
  end

  def planned_unit_ids=(ids)
    @planned_unit_ids = Array(ids).compact_blank.map(&:to_i).uniq
  end

  scope :upcoming, -> { where("events.ends_at > ?", Time.current).order(:starts_at) }

  # Total spots: the override if the organizer set one, otherwise what the locked/planned units hold.
  def capacity
    capacity_override || Unit.where(id: allocations.select(:unit_id)).sum(:capacity)
  end

  def spots_taken
    registrations.confirmed.sum(:spots)
  end

  # Players can register for events whose size is the limit (open play, special classes).
  # Tournaments take teams, which is a separate flow.
  def registrable_kind?
    open_play? || special_class?
  end

  # Open for new requests: published, in the future, inside the registration window.
  def accepting_registrations?(now = Time.current)
    published? && registrable_kind? && starts_at > now &&
      (registration_opens_at.nil? || registration_opens_at <= now) &&
      (registration_closes_at.nil? || now <= registration_closes_at)
  end

  # Until when a confirmed player may cancel on their own.
  def cancellation_deadline
    cancel_until || starts_at
  end

  # Calendar invite for the confirmation email.
  def to_ics
    stamp = ->(time) { time.utc.strftime("%Y%m%dT%H%M%SZ") }
    escape = ->(text) { text.to_s.gsub("\\") { "\x5C\x5C" }.gsub(";") { "\x5C;" }.gsub(",") { "\x5C," }.gsub(/\r?\n/) { "\x5Cn" } }
    [
      "BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Auna//Bookings//EN", "CALSCALE:GREGORIAN", "METHOD:PUBLISH",
      "BEGIN:VEVENT",
      "UID:event-#{id}@#{account.host}",
      "DTSTAMP:#{stamp.call(Time.current)}",
      "DTSTART:#{stamp.call(starts_at)}",
      "DTEND:#{stamp.call(ends_at)}",
      "SUMMARY:#{escape.call(title)}",
      "LOCATION:#{escape.call([ location.name, location.address ].compact_blank.join(", "))}",
      "END:VEVENT", "END:VCALENDAR"
    ].join("\r\n") + "\r\n"
  end

  def spots_left
    [ capacity - spots_taken, 0 ].max
  end

  # Plan one unit for this draft. By default it is planned for the whole event; give a
  # narrower window to use it for part of the time (Court 3 only in the afternoon).
  def plan_unit!(unit, starts_at: self.starts_at, ends_at: self.ends_at)
    raise InvalidTransition, "Only drafts can be re-planned" unless draft?

    allocations.create!(unit: unit, kind: :event, state: :planned, starts_at: starts_at, ends_at: ends_at)
  end

  # Replace the draft's planned units with these, all for the same window.
  def plan_units!(units, **window)
    raise InvalidTransition, "Only drafts can be re-planned" unless draft?

    transaction do
      allocations.planned.delete_all
      Array(units).each { |unit| plan_unit!(unit, **window) }
    end
  end

  # Lock every planned unit, or none of them.
  def publish!
    raise InvalidTransition, "Only drafts can be published" unless draft?
    raise NothingToPublish, "Plan at least one unit first" unless allocations.planned.exists?

    transaction(requires_new: true) do
      conflicts = allocations.planned.flat_map { |allocation| allocation.conflicts.to_a }
      raise UnitUnavailable.new(conflicts) if conflicts.any?

      allocations.planned.find_each { |allocation| allocation.update!(state: :locked) }
      update!(status: :published, published_at: Time.current)
    end
  rescue ActiveRecord::StatementInvalid => error
    # Lost a race with a concurrent booking: the database constraint caught it.
    raise UnitUnavailable.new unless error.cause.is_a?(PG::ExclusionViolation)
    raise
  end

  # Free the units right away, cancel everyone's registration and tell them by email.
  def cancel!
    raise InvalidTransition, "Event is already cancelled" if cancelled?

    affected = registrations.live.includes(:user).to_a
    transaction(requires_new: true) do
      allocations.delete_all
      registrations.live.update_all(status: "cancelled", cancelled_at: Time.current, updated_at: Time.current)
      update!(status: :cancelled, cancelled_at: Time.current)
    end
    affected.each { |registration| RegistrationsMailer.event_cancelled(registration).deliver_later }
  end

  private
    def replan_units
      plan_units!(@planned_units)
      @planned_unit_ids = nil
    end

    def starts_in_the_future
      errors.add(:starts_at, :in_the_past) if starts_at && starts_at <= Time.current
    end

    def host_is_staff
      return unless host_id
      errors.add(:host, :invalid) unless host&.owner? || host&.admin? || host&.staff?
    end

    # Units must exist for this business, be active, belong to the event's location, and the
    # event's times must sit on each unit's slot grid.
    def planned_units_are_usable
      if @planned_unit_ids.empty?
        errors.add(:planned_unit_ids, :blank)
        return
      end

      @planned_units = Unit.active.where(id: @planned_unit_ids).includes(:location).order(:position, :name).to_a
      return errors.add(:planned_unit_ids, :invalid) if @planned_units.size != @planned_unit_ids.size
      return errors.add(:planned_unit_ids, :wrong_location) if @planned_units.any? { |unit| unit.location_id != location_id }
      return unless starts_at && ends_at && ends_at > starts_at

      @planned_units.each do |unit|
        allocation = Allocation.new(unit: unit, kind: :event, starts_at: starts_at, ends_at: ends_at)
        allocation.valid?
        allocation.errors.messages_for(:starts_at).concat(allocation.errors.messages_for(:ends_at)).each do |message|
          errors.add(:base, "#{unit.name}: #{message}")
        end
      end
    end

    def ends_after_starts
      errors.add(:ends_at, :greater_than, count: I18n.l(starts_at, format: :short)) if starts_at && ends_at && ends_at <= starts_at
    end

    def registration_window_is_sane
      if registration_closes_at && starts_at && registration_closes_at > starts_at
        errors.add(:registration_closes_at, :on_or_before_start)
      end
      if cancel_until && starts_at && cancel_until > starts_at
        errors.add(:cancel_until, :on_or_before_start)
      end
    end

    # Moving a published event would silently move its locks; that needs its own flow.
    def schedule_frozen_once_published
      return unless status_was == "published"
      errors.add(:starts_at, :frozen) if starts_at_changed?
      errors.add(:ends_at, :frozen) if ends_at_changed?
      errors.add(:location, :frozen) if location_id_changed?
    end
end
