# Fail loudly: any query on a tenant-scoped model without a tenant set raises
# ActsAsTenant::Errors::NoTenantSet instead of silently returning every tenant's rows.
ActsAsTenant.configure do |config|
  config.require_tenant = true
end
