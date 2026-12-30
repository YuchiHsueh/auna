# Self-service sign-up for customers of the current business.
class RegistrationsController < ApplicationController
  allow_unauthenticated_access only: %i[ new create ]
  rate_limit to: 10, within: 3.minutes, only: :create, with: -> { redirect_to new_registration_path, alert: t("sessions.rate_limited") }

  def new
    @user = User.new
  end

  def create
    # Role is never taken from params: public sign-ups are always customers.
    @user = User.new(registration_params.merge(role: :customer))

    if @user.save(context: :registration)
      start_new_session_for @user
      EmailVerificationsMailer.confirm(@user).deliver_later
      redirect_to root_path, notice: t("registrations.created", name: @user.first_name, email: @user.email_address)
    else
      render :new, status: :unprocessable_entity
    end
  end

  private
    def registration_params
      params.expect(user: [ :first_name, :last_name, :email_address, :phone, :dni, :password, :password_confirmation ])
    end
end
