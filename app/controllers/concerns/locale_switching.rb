# Spanish by default, English as an option. Precedence:
# cookie (set by LocalesController) > the business's locale > app default.
module LocaleSwitching
  extend ActiveSupport::Concern

  included do
    around_action :switch_locale
  end

  private
    def switch_locale(&block)
      I18n.with_locale(preferred_locale, &block)
    end

    def preferred_locale
      candidates = [ cookies[:locale], Current.account&.locale ].map(&:to_s)
      candidates.find { |l| I18n.available_locales.map(&:to_s).include?(l) } || I18n.default_locale
    end
end
