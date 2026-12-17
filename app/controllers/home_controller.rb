class HomeController < ApplicationController
  allow_unauthenticated_access
  allow_platform_host

  def show
    render :platform unless current_account
  end
end
