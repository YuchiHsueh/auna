class ApplicationController < ActionController::Base
  # Order matters: the tenant must be resolved before authentication looks up sessions.
  include TenantResolution
  include LocaleSwitching
  include Authentication
  include ProfileCompletion
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern

  # Changes to the importmap will invalidate the etag for HTML responses
  stale_when_importmap_changes
end
