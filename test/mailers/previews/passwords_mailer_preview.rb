# Preview all emails at http://localhost:3000/rails/mailers/passwords_mailer
class PasswordsMailerPreview < ActionMailer::Preview
  # Preview this email at http://localhost:3000/rails/mailers/passwords_mailer/reset
  def reset
    ActsAsTenant.with_tenant(Account.first) { PasswordsMailer.reset(User.first) }
  end
end
