require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Auna
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.1

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"

    # Spanish first, English as an option. Every user-facing string goes through I18n.
    config.i18n.available_locales = %i[es en]
    config.i18n.default_locale = :es
    config.i18n.fallbacks = [ :es ]

    # Each business lives on its own subdomain: <subdomain>.<base_domain>
    # Dev/test use "localhost" (e.g. http://padelclub.localhost:3000).
    config.x.base_domain = ENV.fetch("BASE_DOMAIN", "localhost")
    # Public URL of the platform host itself (no tenant). Google redirects back here.
    config.x.platform_url = ENV.fetch("PLATFORM_URL", "http://localhost:3000")
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
