# Resolves the current business (Account) from the request's subdomain and runs the
# whole request inside that tenant, so every tenant-scoped query is filtered by account_id.
#
#   padelclub.auna.app  => Account(subdomain: "padelclub")
#   auna.app            => platform host, no tenant (only controllers that opt in)
#   unknown.auna.app    => 404
module TenantResolution
  extend ActiveSupport::Concern

  included do
    class_attribute :platform_host_allowed, default: false
    around_action :run_within_tenant
    helper_method :current_account
  end

  class_methods do
    # For controllers that may also be served on the bare platform host (no tenant).
    def allow_platform_host
      self.platform_host_allowed = true
    end
  end

  private
    def current_account
      Current.account
    end

    def run_within_tenant(&block)
      sub = Account.subdomain_from(request.host)
      account = Account.find_by(subdomain: sub) if sub

      if sub && account.nil?
        render_not_found
      elsif account
        Current.account = account
        ActsAsTenant.with_tenant(account) { Time.use_zone(account.time_zone, &block) }
      else
        # Platform host: no tenant. Anything touching tenant data raises NoTenantSet.
        return render_not_found unless platform_host_allowed?
        block.call
      end
    end

    def platform_host_allowed?
      self.class.platform_host_allowed
    end

    def render_not_found
      render file: Rails.public_path.join("404.html"), status: :not_found, layout: false
    end
end
