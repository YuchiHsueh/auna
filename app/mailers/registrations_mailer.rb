# Emails about a player's registration, written in the business's language and linking back
# to the business's own subdomain.
class RegistrationsMailer < ApplicationMailer
  # The player asked for a spot; a manager still has to approve it.
  def requested(registration)
    compose(registration, :requested)
  end

  # Approved: the spot is held. Includes a calendar invite.
  def approved(registration)
    compose(registration, :approved) do
      @unit_names = @event.unit_names
      attachments["#{@event.title.parameterize.presence || "event"}.ics"] = { mime_type: "text/calendar", content: @event.to_ics }
    end
  end

  def rejected(registration)
    compose(registration, :rejected)
  end

  # A manager removed a confirmed player.
  def removed_by_club(registration)
    compose(registration, :removed_by_club)
  end

  # The whole event was cancelled by the club.
  def event_cancelled(registration)
    compose(registration, :event_cancelled)
  end

  private
    # Runs inside the registration's business, so it also works outside a request or job.
    def compose(registration, kind, &block)
      @account = registration.account

      ActsAsTenant.with_tenant(@account) do
        @registration = registration
        @event = registration.event
        @user = registration.user
        @zone = @account.time_zone
        @reservations_url = reservations_url(**@account.url_options)

        I18n.with_locale(@account.locale) do
          block&.call
          mail to: @user.email_address, subject: t("registrations_mailer.#{kind}.subject", event: @event.title), template_name: kind.to_s
        end
      end
    end
end
