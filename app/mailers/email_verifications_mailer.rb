# The link that proves a new user owns the email address they signed up with.
class EmailVerificationsMailer < ApplicationMailer
  def confirm(user)
    @account = user.account

    ActsAsTenant.with_tenant(@account) do
      @user = user
      @url = email_verification_confirmation_url(user.generate_token_for(:email_verification), **@account.url_options)

      I18n.with_locale(@account.locale) do
        mail to: user.email_address, subject: t("email_verifications_mailer.confirm.subject", account: @account.name)
      end
    end
  end
end
