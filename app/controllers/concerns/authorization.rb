# Role checks. Everything here assumes a signed-in user of the current business.
module Authorization
  extend ActiveSupport::Concern

  class_methods do
    # Owners and admins only.
    def require_manager
      before_action :ensure_manager
    end
  end

  private
    def ensure_manager
      return if Current.user&.manager?
      redirect_to root_path, alert: t("authorization.forbidden")
    end
end
