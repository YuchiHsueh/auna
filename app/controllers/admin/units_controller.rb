module Admin
  class UnitsController < BaseController
    require_manager
    before_action :load_options, only: %i[ new create edit update ]
    before_action :set_unit, only: %i[ edit update ]

    def index
      @units = Unit.includes(:location, :unit_type).order(:location_id, :position, :name)
    end

    def new
      @unit = Unit.new(location: @locations.first, unit_type: @unit_types.first)
    end

    def create
      @unit = Unit.new(unit_params)

      if @unit.save
        redirect_to admin_units_path, notice: t(".created", name: @unit.name)
      else
        render :new, status: :unprocessable_entity
      end
    end

    def edit
    end

    def update
      if @unit.update(unit_params)
        redirect_to admin_units_path, notice: t(".updated", name: @unit.name)
      else
        render :edit, status: :unprocessable_entity
      end
    end

    private
      # Lookups go through tenant-scoped models, so another business's records are never found.
      def set_unit
        @unit = Unit.find(params[:id])
      end

      def load_options
        @locations = Location.order(:name)
        @unit_types = UnitType.order(:name)
      end

      def unit_params
        params.expect(unit: [ :name, :location_id, :unit_type_id, :capacity, :slot_minutes, :position, :active ])
      end
  end
end
