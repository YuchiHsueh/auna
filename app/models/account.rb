# An Account is a tenant: one business (a padel club, a workshop, a barber shop...).
# It lives on its own subdomain and owns all of its data.
class Account < ApplicationRecord
  RESERVED_SUBDOMAINS = %w[www app admin api mail email assets static help support status billing].freeze

  has_many :users, dependent: :destroy

  normalizes :subdomain, with: ->(s) { s.to_s.strip.downcase }

  validates :name, presence: true
  validates :subdomain, presence: true, uniqueness: true,
                        format: { with: /\A[a-z0-9]([a-z0-9-]{1,61}[a-z0-9])\z/ },
                        exclusion: { in: RESERVED_SUBDOMAINS }
  validates :time_zone, inclusion: { in: ->(_) { ActiveSupport::TimeZone.all.map { |z| z.tzinfo.name } + [ "UTC" ] } }
  validates :locale, inclusion: { in: ->(_) { I18n.available_locales.map(&:to_s) } }

  def self.find_by_host(host)
    sub = subdomain_from(host)
    find_by(subdomain: sub) if sub
  end

  # "padelclub.localhost" => "padelclub"; nil for the bare platform host or foreign hosts.
  def self.subdomain_from(host)
    base = Rails.configuration.x.base_domain
    host = host.to_s.downcase
    return unless host.end_with?(".#{base}")
    sub = host.delete_suffix(".#{base}")
    sub unless sub.empty? || sub.include?(".")
  end

  def host
    "#{subdomain}.#{Rails.configuration.x.base_domain}"
  end

  # Keep every link generated for this account (mailers, redirects from the platform host)
  # on its own subdomain, with the platform's scheme and port.
  def url_options
    uri = URI.parse(Rails.configuration.x.platform_url)
    { protocol: uri.scheme, host: host, port: (uri.port unless uri.port == uri.default_port) }.compact
  end
end
