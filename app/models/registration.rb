# A player's request for spot(s) in an event, approved or declined by a manager.
#
#   pending ──approve!──> confirmed ──cancel!──> cancelled
#      │  └──reject!──> rejected
#      └──cancel!──> cancelled
#
# Only confirmed registrations hold spots. Approving is the one step that can overbook, so it
# locks the event row and re-counts the spots before confirming.
class Registration < ApplicationRecord
  MAX_SPOTS = 2

  class NotEnoughSpots < StandardError; end
  class InvalidTransition < StandardError; end

  acts_as_tenant :account

  belongs_to :event
  belongs_to :user
  belongs_to :decided_by, class_name: "User", optional: true

  enum :status, { pending: "pending", confirmed: "confirmed", rejected: "rejected", cancelled: "cancelled" }, default: :pending

  scope :live, -> { where(status: %w[ pending confirmed ]) }
  # Registrations for events that have not finished. Past ones can no longer be acted on.
  scope :for_upcoming_events, -> { joins(:event).where("events.ends_at > ?", Time.current) }
  scope :in_queue_order, -> { order(:created_at, :id) }

  validates :spots, numericality: { only_integer: true, greater_than_or_equal_to: 1, less_than_or_equal_to: MAX_SPOTS }
  validates :user_id, uniqueness: { scope: :event_id, conditions: -> { live } }, if: :live?
  validate :event_accepts_requests, on: :create

  # What the player quotes to the club: "R-00042".
  def reference
    "R-#{id.to_s.rjust(5, "0")}"
  end

  def live?
    pending? || confirmed?
  end

  # While the event is full for this request, it waits in line.
  def waitlisted?
    pending? && event.spots_left < spots
  end

  # 1 for the first pending request, 2 for the next...
  def queue_position
    return unless pending?
    event.registrations.pending.where("registrations.created_at < ? OR (registrations.created_at = ? AND registrations.id < ?)", created_at, created_at, id).count + 1
  end

  # Players may withdraw a request (still pending) until the event starts. Once the club
  # confirmed a spot, only the club can remove it.
  def cancellable_by_player?
    pending? && Time.current < event.starts_at
  end

  def approve!(by:)
    event.with_lock do
      reload
      raise InvalidTransition, "Only pending requests can be approved" unless pending?
      raise InvalidTransition, "The event already started" if event.starts_at <= Time.current
      raise NotEnoughSpots if event.spots_left < spots

      update!(status: :confirmed, decided_by: by, decided_at: Time.current, decision_note: nil)
    end
    RegistrationsMailer.approved(self).deliver_later if account.send_approval_emails?
    self
  end

  def reject!(by:, note: nil)
    raise InvalidTransition, "Only pending requests can be rejected" unless pending?

    update!(status: :rejected, decided_by: by, decided_at: Time.current, decision_note: note.presence)
    RegistrationsMailer.rejected(self).deliver_later
    self
  end

  # `by` is the manager who removed the person, or nil when the player withdrew.
  def cancel!(by: nil)
    raise InvalidTransition, "Only live registrations can be cancelled" unless live?

    was_confirmed = confirmed?
    update!(status: :cancelled, cancelled_at: Time.current, decided_by: by || decided_by)
    RegistrationsMailer.removed_by_club(self).deliver_later if by && was_confirmed
    self
  end

  private
    def event_accepts_requests
      errors.add(:base, :event_not_open) if event && !event.accepting_registrations?
    end
end
