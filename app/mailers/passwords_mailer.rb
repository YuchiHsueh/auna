class PasswordsMailer < ApplicationMailer
  def reset(user)
    @user = user
    @account = user.account

    # Email is written in the business's language and links back to its own subdomain.
    I18n.with_locale(@account.locale) do
      mail subject: t(".subject", account: @account.name), to: user.email_address
    end
  end
end
