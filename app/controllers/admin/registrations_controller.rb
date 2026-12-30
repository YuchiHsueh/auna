module Admin
  # The approval inbox: who asked for a spot, in which event, with their contact data.
  class RegistrationsController < BaseController
    TABS = { "pending" => %w[ pending ], "confirmed" => %w[ confirmed ], "closed" => %w[ rejected cancelled ] }.freeze

    before_action :set_registration, only: %i[ approve reject cancel ]

    def index
      @tab = TABS.key?(params[:tab]) ? params[:tab] : "pending"
      # The counts match what each tab lists: pending and confirmed requests only count while
      # their event hasn't finished; the closed history counts everything.
      upcoming = Registration.for_upcoming_events.group("registrations.status").count
      history = Registration.group(:status).count
      @counts = TABS.to_h { |tab, statuses| [ tab, (tab == "closed" ? history : upcoming).values_at(*statuses).compact.sum ] }

      scope = Registration.where(status: TABS[@tab]).joins(:event).includes(:user, :decided_by, event: :location)
      scope = if @tab == "closed"
        scope.order("registrations.updated_at DESC").limit(100)
      else
        scope.for_upcoming_events.order("events.starts_at ASC", "registrations.created_at ASC", "registrations.id ASC")
      end
      @registrations_by_event = scope.group_by(&:event)
    end

    def approve
      @registration.approve!(by: Current.user)
      redirect_back_or_to admin_registrations_path, notice: t(".approved", name: @registration.user.full_name)
    rescue Registration::NotEnoughSpots
      redirect_back_or_to admin_registrations_path, alert: t(".not_enough_spots")
    rescue Registration::InvalidTransition
      redirect_back_or_to admin_registrations_path, alert: t(".unavailable")
    end

    def reject
      @registration.reject!(by: Current.user, note: params[:note].to_s.strip.first(500))
      redirect_back_or_to admin_registrations_path, notice: t(".rejected", name: @registration.user.full_name)
    rescue Registration::InvalidTransition
      redirect_back_or_to admin_registrations_path, alert: t(".unavailable")
    end

    # Removes a confirmed player (or withdraws a pending request) on the club's side.
    def cancel
      @registration.cancel!(by: Current.user)
      redirect_back_or_to admin_registrations_path, notice: t(".cancelled", name: @registration.user.full_name)
    rescue Registration::InvalidTransition
      redirect_back_or_to admin_registrations_path, alert: t(".unavailable")
    end

    private
      # Tenant-scoped lookup: another business's registration is a 404.
      def set_registration
        @registration = Registration.find(params[:id])
      end
  end
end
