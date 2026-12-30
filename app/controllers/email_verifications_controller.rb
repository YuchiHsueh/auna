# Confirms that a user owns their email address.
#
# The emailed link only *shows* a page with a button; confirming is a separate PATCH. That way
# mail scanners and link previews, which open every link in a message, cannot use up the
# token before the person gets to it. The token itself is single use (see
# User.generates_token_for :email_verification).
class EmailVerificationsController < ApplicationController
  allow_unauthenticated_access only: %i[ show update ]
  skip_before_action :require_complete_profile # confirming an email must work before the profile is complete
  rate_limit to: 20, within: 3.minutes, only: %i[ show update ], with: -> { head :too_many_requests }
  rate_limit to: 3, within: 10.minutes, only: :create, with: -> { redirect_back_or_to root_path, alert: t("sessions.rate_limited") }

  before_action :set_user_from_token, only: %i[ show update ]
  before_action :keep_token_private, only: %i[ show update ]

  def show
    render :invalid, status: :gone unless @user
  end

  def update
    return render :invalid, status: :gone unless @user

    @user.verify_email!
    redirect_to(authenticated? ? root_path : new_session_path, notice: t(".verified"))
  end

  # Send a fresh link to the signed-in user.
  def create
    if Current.user.email_verified?
      redirect_back_or_to root_path, notice: t(".already")
    else
      EmailVerificationsMailer.confirm(Current.user).deliver_later
      redirect_back_or_to root_path, notice: t(".sent", email: Current.user.email_address)
    end
  end

  private
    # Tenant-scoped, so a token made for another business's user finds nobody.
    def set_user_from_token
      @user = User.find_by_token_for(:email_verification, params[:token])
    end

    def keep_token_private
      response.headers["Cache-Control"] = "no-store"
      response.headers["Referrer-Policy"] = "no-referrer"
    end
end
