# The signed-in user's own contact data. Email is not editable here.
class ProfilesController < ApplicationController
  skip_before_action :require_complete_profile

  def edit
    @user = Current.user
  end

  def update
    @user = Current.user
    @user.assign_attributes(profile_params)

    if @user.save(context: :profile)
      redirect_to after_profile_path, notice: t(".updated")
    else
      render :edit, status: :unprocessable_entity
    end
  end

  private
    # Only ever a path on this same site (we store request.fullpath, never a full URL).
    def after_profile_path
      path = session.delete(:return_to_after_profile).to_s
      path.start_with?("/") && !path.start_with?("//") ? path : root_path
    end

    def profile_params
      params.expect(user: [ :first_name, :last_name, :phone, :dni ])
    end
end
