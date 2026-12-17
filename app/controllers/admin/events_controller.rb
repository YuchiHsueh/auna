module Admin
  # Create, edit, publish and cancel events. Drafts only *plan* units; publishing is what
  # locks them, all or nothing, and fails with the list of what is already taken.
  class EventsController < BaseController
    DRAFT_PARAMS = [ :kind, :title, :description, :location_id, :starts_at, :ends_at, :capacity_override,
                     :registration_opens_at, :registration_closes_at, :cancel_until, :host_id, { planned_unit_ids: [] } ].freeze
    PUBLISHED_PARAMS = [ :title, :description, :capacity_override, :registration_opens_at,
                         :registration_closes_at, :cancel_until, :host_id ].freeze

    before_action :set_event, only: %i[ show edit update destroy publish cancel ]
    before_action :ensure_editable, only: %i[ edit update ]
    before_action :load_form_options, only: %i[ new create edit update ]

    def index
      @events = Event.where.not(status: :cancelled).where("events.ends_at > ?", Time.current).includes(:location).order(:starts_at)
      by_event = Registration.where(event_id: @events.map(&:id)).group(:event_id, :status).count
      @counts = Hash.new { |hash, id| hash[id] = Hash.new(0) }
      by_event.each { |(event_id, status), count| @counts[event_id][status] = count }
    end

    def show
      registrations = @event.registrations.includes(:user, :decided_by).in_queue_order
      @confirmed = registrations.select(&:confirmed?)
      @pending = registrations.select(&:pending?)
      @closed = registrations.select { |registration| registration.rejected? || registration.cancelled? }
      @allocations = @event.allocations.includes(:unit).order(:starts_at, :id)
    end

    def new
      starts_at = Time.zone.now.tomorrow.change(hour: 19)
      @event = Event.new(location: @locations.first, starts_at: starts_at, ends_at: starts_at + 2.hours)
    end

    def create
      @event = Event.new(event_params.merge(created_by: Current.user))

      if @event.save
        params[:commit_action] == "publish" ? publish_and_redirect(@event) : redirect_to(admin_event_path(@event), notice: t(".saved_draft"))
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @event.update(event_params)
        params[:commit_action] == "publish" && @event.draft? ? publish_and_redirect(@event) : redirect_to(admin_event_path(@event), notice: t(".updated"))
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def publish
      publish_and_redirect(@event)
    end

    def cancel
      return redirect_to(admin_event_path(@event), alert: t(".not_published")) unless @event.published?

      affected = @event.registrations.live.count
      @event.cancel!
      redirect_to admin_event_path(@event), notice: t(".cancelled", count: affected)
    end

    # Only drafts can be deleted; published events are cancelled so players are told.
    def destroy
      return redirect_to(admin_event_path(@event), alert: t(".only_drafts")) unless @event.draft?

      @event.destroy
      redirect_to admin_events_path, notice: t(".deleted", title: @event.title)
    end

    private
      # Tenant-scoped lookup: another business's event is a 404.
      def set_event
        @event = Event.includes(:location, :host).find(params[:id])
      end

      def ensure_editable
        redirect_to admin_event_path(@event), alert: t("admin.events.update.cancelled_locked") if @event.cancelled?
      end

      def load_form_options
        @locations = Location.order(:name)
        @units = Unit.active.includes(:location).order(:location_id, :position, :name).group_by(&:location)
        @hosts = User.where(role: %w[ owner admin staff ]).order(:first_name, :last_name)
      end

      # Status, account and creator are never taken from the form. Once published, the schedule,
      # location and units are frozen (changing them would silently move the locks).
      def event_params
        keys = @event&.persisted? && !@event.draft? ? PUBLISHED_PARAMS : DRAFT_PARAMS
        params.expect(event: keys)
      end

      def publish_and_redirect(event)
        event.publish!
        redirect_to admin_event_path(event), notice: t("admin.events.publish.published")
      rescue Event::UnitUnavailable => error
        redirect_to admin_event_path(event), alert: t("admin.events.publish.unavailable", conflicts: conflict_summary(error.conflicts))
      rescue Event::NothingToPublish
        redirect_to edit_admin_event_path(event), alert: t("admin.events.publish.no_units")
      rescue Event::InvalidTransition
        redirect_to admin_event_path(event), alert: t("admin.events.publish.not_draft")
      end

      # "Cancha 1 (Juego abierto, 19:00–21:00)"
      def conflict_summary(conflicts)
        conflicts.uniq.map do |allocation|
          what = allocation.kind_event? ? allocation.event.title : t("allocation_kinds.#{allocation.kind}")
          starts = allocation.starts_at.in_time_zone(Time.zone)
          ends = allocation.ends_at.in_time_zone(Time.zone)
          "#{allocation.unit.name} (#{what}, #{l(starts, format: "%a %-d %b")} #{l(starts, format: "%H:%M")}–#{l(ends, format: "%H:%M")})"
        end.to_sentence
      end
  end
end
