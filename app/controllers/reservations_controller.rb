# A player's own requests for spots. Requesting does not hold a spot: a manager approves it.
class ReservationsController < ApplicationController
  before_action :set_event, only: %i[ create destroy ]
  rate_limit to: 20, within: 1.minute, only: :create, with: -> { redirect_to events_path, alert: t("sessions.rate_limited") }

  def index
    registrations = Registration.where(user: Current.user).includes(event: :location).to_a
    @upcoming, @past = registrations.partition { |registration| registration.event.ends_at > Time.current }
    @upcoming.sort_by! { |registration| registration.event.starts_at }
    @past.sort_by! { |registration| registration.event.starts_at }.reverse!
  end

  def create
    return redirect_to(event_path(@event), alert: t(".unverified")) unless Current.user.email_verified?

    registration = Registration.new(event: @event, user: Current.user, spots: spots_param)

    if registration.save
      RegistrationsMailer.requested(registration).deliver_later
      redirect_to event_path(@event), notice: t(".requested")
    else
      redirect_to event_path(@event), alert: registration.errors.full_messages.to_sentence
    end
  rescue ActiveRecord::RecordNotUnique
    redirect_to event_path(@event), alert: t(".already")
  end

  def destroy
    registration = Registration.live.find_by!(event: @event, user: Current.user)

    if registration.cancellable_by_player?
      registration.cancel!
      redirect_to reservations_path, notice: t(".cancelled", event: @event.title)
    else
      redirect_to event_path(@event), alert: t(".too_late")
    end
  end

  private
    # Players only ever see published events; anything else is a 404.
    def set_event
      @event = Event.published.find(params[:event_id])
    end

    def spots_param
      params.fetch(:reservation, {}).permit(:spots)[:spots].presence || 1
    end
end
