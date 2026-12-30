# Role checks. Everything here assumes a signed-in user of the current business.
module Authorization
  extend ActiveSupport::Concern

  class_methods do
    # Superadmins, admins and operators: the business's team.
    def require_team
      before_action :ensure_team
    end

    # Superadmins and admins: whoever sets things up (events, units).
    def require_manager
      before_action :ensure_manager
    end
  end

  private
    def ensure_team
      forbid unless Current.user&.team?
    end

    def ensure_manager
      forbid unless Current.user&.manager?
    end

    def forbid
      redirect_to root_path, alert: t("authorization.forbidden")
    end
end
