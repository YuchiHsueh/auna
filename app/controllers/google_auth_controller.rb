# Google sign-in/sign-up on a business's subdomain. See GoogleOauth for the whole flow.
class GoogleAuthController < ApplicationController
  NONCE_COOKIE = :google_oauth_nonce

  allow_unauthenticated_access
  skip_before_action :require_complete_profile
  rate_limit to: 20, within: 3.minutes, only: :start, with: -> { redirect_to new_session_path, alert: t("sessions.rate_limited") }

  # Step 1: send the browser to Google.
  def start
    return redirect_to(new_session_path, alert: t("google.unavailable")) unless GoogleOauth.enabled?

    # Ties the round trip to this browser, so a link crafted by someone else cannot log
    # a victim into the attacker's Google account.
    nonce = SecureRandom.urlsafe_base64(24)
    cookies[NONCE_COOKIE] = { value: nonce, httponly: true, same_site: :lax, secure: Rails.env.production?, expires: 10.minutes.from_now }

    state = GoogleOauth::State.issue(subdomain: current_account.subdomain, nonce: nonce)
    redirect_to GoogleOauth.current.authorization_url(state: state), allow_other_host: true
  end

  # Step 3: the platform host sends the browser back here with Google's answer.
  def finish
    return redirect_to(new_session_path, alert: failure_message(params[:error])) if params[:error].present?

    handoff = GoogleOauth::Handoff.open(params[:token])
    return redirect_to(new_session_path, alert: t("google.failed")) unless handoff_valid?(handoff)

    cookies.delete(NONCE_COOKIE) # single use: replaying the link fails
    result = GoogleSignIn.call(profile_from(handoff))
    start_new_session_for result.user

    if result.user.profile_complete?
      redirect_to after_authentication_url, notice: t("google.signed_in")
    else
      redirect_to edit_profile_path, notice: t("profiles.complete_to_continue")
    end
  rescue GoogleSignIn::Rejected
    redirect_to new_session_path, alert: t("google.unverified")
  end

  private
    def handoff_valid?(handoff)
      nonce = cookies[NONCE_COOKIE].to_s
      handoff.present? && nonce.present? &&
        handoff["account_id"] == current_account.id &&
        ActiveSupport::SecurityUtils.secure_compare(handoff["nonce"].to_s, nonce)
    end

    def profile_from(handoff)
      GoogleOauth::Profile.new(**handoff.fetch("profile").symbolize_keys)
    end

    def failure_message(error)
      error == "cancelled" ? t("google.cancelled") : t("google.failed")
    end
end
