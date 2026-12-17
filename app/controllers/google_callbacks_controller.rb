# Google's single, fixed redirect target. Served on the platform host (no tenant): it
# verifies the signed state, reads who signed in, and hands the result back to the
# business's own subdomain, which creates the session.
class GoogleCallbacksController < ApplicationController
  allow_unauthenticated_access
  allow_platform_host
  skip_before_action :require_complete_profile
  rate_limit to: 30, within: 3.minutes, only: :show, with: -> { head :too_many_requests }

  def show
    return render_not_found if current_account # only meaningful on the platform host

    state = GoogleOauth::State.read(params[:state])
    return head :bad_request unless state

    account = Account.find_by(subdomain: state["sub"])
    return render_not_found unless account

    if params[:error].present?
      return redirect_to finish_url(account, error: "cancelled"), allow_other_host: true
    end

    begin
      profile = GoogleOauth.current.profile_for(code: params[:code])
    rescue GoogleOauth::Error => error
      Rails.logger.warn("Google sign-in failed: #{error.message}")
      return redirect_to finish_url(account, error: "failed"), allow_other_host: true
    end

    token = GoogleOauth::Handoff.seal(account_id: account.id, nonce: state["nonce"], profile: profile)
    redirect_to finish_url(account, token: token), allow_other_host: true
  end

  private
    # The target host is built from our own Account record, never from request input.
    def finish_url(account, **query)
      google_auth_finish_url(**query, **account.url_options)
    end
end
