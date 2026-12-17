class ApplicationMailer < ActionMailer::Base
  default from: -> { ENV.fetch("MAILER_FROM", "Auna <no-reply@auna.local>") }
  layout "mailer"
  helper ApplicationHelper
end
