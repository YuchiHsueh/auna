module Admin
  # The day at a glance: every unit with its schedule and what occupies it.
  class DashboardsController < BaseController
    def show
      @date = requested_date
      @schedule = DaySchedule.new(date: @date, include_drafts: Current.user.manager?)
    end

    private
      def requested_date
        Date.iso8601(params[:date].to_s)
      rescue Date::Error
        Time.zone.today
      end
  end
end
