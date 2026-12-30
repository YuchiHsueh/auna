module Admin
  # Everything under /admin is for the business's team. Controllers that change how the
  # business is set up (events, units) narrow it further with `require_manager`.
  class BaseController < ApplicationController
    include Authorization
    require_team
  end
end
