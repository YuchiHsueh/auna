# What players see: upcoming published events and their open spots. Public, so people can look
# before signing up; reserving needs an account.
class EventsController < ApplicationController
  allow_unauthenticated_access

  def index
    @events = Event.published.upcoming.includes(:location).to_a
  end

  def show
    @event = Event.published.find(params[:id])
    @registration = Registration.live.find_by(event: @event, user: Current.user) if authenticated?
    @confirmed = @event.registrations.confirmed.includes(:user).order(:decided_at, :id) if @event.registrable_kind?
  end
end
