module Admin
  # Everything under /admin is for the business's owners and admins.
  class BaseController < ApplicationController
    include Authorization
    require_manager
  end
end
