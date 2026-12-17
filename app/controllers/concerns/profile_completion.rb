# Booking needs real contact data. People who signed up with Google arrive without a last
# name, phone or DNI, so they are sent to complete their profile before anything else.
module ProfileCompletion
  extend ActiveSupport::Concern

  included do
    before_action :require_complete_profile
  end

  private
    def require_complete_profile
      return unless Current.account && authenticated?
      return if Current.user.profile_complete?

      session[:return_to_after_profile] = request.fullpath if request.method == "GET"
      redirect_to edit_profile_path, notice: t("profiles.complete_to_continue")
    end
end
