module Admin
  # Business-wide settings. For the people who set the business up, not the front desk.
  class SettingsController < BaseController
    require_manager

    def show
      @account = Current.account
    end

    def update
      @account = Current.account

      if @account.update(settings_params)
        redirect_to admin_settings_path, notice: t(".saved")
      else
        render :show, status: :unprocessable_entity
      end
    end

    private
      def settings_params
        params.expect(account: [ :send_approval_emails ])
      end
  end
end
