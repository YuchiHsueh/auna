class LocalesController < ApplicationController
  allow_unauthenticated_access
  allow_platform_host
  skip_before_action :require_complete_profile

  def update
    locale = params[:locale].to_s
    if I18n.available_locales.map(&:to_s).include?(locale)
      cookies[:locale] = { value: locale, expires: 1.year.from_now, same_site: :lax }
    end
    redirect_back_or_to root_path, allow_other_host: false
  end
end
