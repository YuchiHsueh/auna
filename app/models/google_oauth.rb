require "net/http"

# Minimal Google OAuth 2.0 / OpenID Connect client (authorization code flow).
#
# Why not OmniAuth: every business lives on its own subdomain, but Google only accepts
# exact, pre-registered redirect URIs. So Google always returns to ONE fixed callback on the
# platform host, and the callback hands the result back to the business's subdomain.
#
#   tenant  GET /auth/google            sets a nonce cookie, redirects to Google (signed `state`)
#   Google  -> platform /auth/google/callback?code&state
#           verifies `state`, exchanges the code, reads the profile from Google,
#           seals it (encrypted, 2 minute expiry) and redirects to the tenant
#   tenant  GET /auth/google/finish?token   checks the nonce cookie matches, signs the user in
#
# Credentials: GOOGLE_CLIENT_ID / GOOGLE_CLIENT_SECRET (env) or credentials.google.client_id/secret.
class GoogleOauth
  class Error < StandardError; end

  Profile = Data.define(:uid, :email, :email_verified, :first_name, :last_name)

  AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth".freeze
  TOKEN_URL = URI("https://oauth2.googleapis.com/token")
  USERINFO_URL = URI("https://openidconnect.googleapis.com/v1/userinfo")

  class << self
    attr_writer :current

    def current
      @current ||= new
    end

    delegate :enabled?, to: :current
  end

  # Signed (not secret) value Google echoes back. Carries which business started the flow
  # and the nonce that ties the round trip to the browser that began it.
  module State
    def self.issue(subdomain:, nonce:)
      verifier.generate({ "sub" => subdomain, "nonce" => nonce }, expires_in: 10.minutes, purpose: :google_oauth_state)
    end

    def self.read(token)
      verifier.verified(token.to_s, purpose: :google_oauth_state)
    end

    def self.verifier
      Rails.application.message_verifier(:google_oauth_state)
    end
  end

  # Encrypted, short-lived package passed from the platform host to the business's subdomain.
  # Encrypted because it carries the person's email and name through the URL.
  module Handoff
    def self.seal(account_id:, nonce:, profile:)
      encryptor.encrypt_and_sign(
        { "account_id" => account_id, "nonce" => nonce, "profile" => profile.to_h.stringify_keys },
        expires_in: 2.minutes, purpose: :google_handoff
      )
    end

    # Returns the payload, or nil if the token is invalid, tampered with or expired.
    def self.open(token)
      encryptor.decrypt_and_verify(token.to_s, purpose: :google_handoff)
    rescue ActiveSupport::MessageEncryptor::InvalidMessage, ArgumentError
      nil
    end

    def self.encryptor
      key = Rails.application.key_generator.generate_key("auna google handoff", 32)
      ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm", serializer: JSON)
    end
  end

  def enabled?
    client_id.present? && client_secret.present?
  end

  def redirect_uri
    "#{Rails.configuration.x.platform_url.to_s.chomp("/")}/auth/google/callback"
  end

  def authorization_url(state:)
    query = { client_id: client_id, redirect_uri: redirect_uri, response_type: "code",
              scope: "openid email profile", state: state, prompt: "select_account" }
    "#{AUTH_URL}?#{query.to_query}"
  end

  # Exchanges the authorization code and returns who signed in, as reported by Google.
  def profile_for(code:)
    raise Error, "missing code" if code.blank?

    info = fetch_userinfo(exchange_code(code))
    email = info.fetch("email")
    Profile.new(uid: info.fetch("sub"), email: email, email_verified: info["email_verified"] == true,
                first_name: info["given_name"].presence || email.split("@").first, last_name: info["family_name"].to_s)
  rescue KeyError, JSON::ParserError, Timeout::Error, SocketError, SystemCallError, OpenSSL::SSL::SSLError => error
    raise Error, "#{error.class}: #{error.message}"
  end

  private
    def client_id
      ENV["GOOGLE_CLIENT_ID"].presence || Rails.application.credentials.dig(:google, :client_id)
    end

    def client_secret
      ENV["GOOGLE_CLIENT_SECRET"].presence || Rails.application.credentials.dig(:google, :client_secret)
    end

    def exchange_code(code)
      request = Net::HTTP::Post.new(TOKEN_URL)
      request.set_form_data(code: code, client_id: client_id, client_secret: client_secret,
                            redirect_uri: redirect_uri, grant_type: "authorization_code")
      JSON.parse(perform(TOKEN_URL, request)).fetch("access_token")
    end

    def fetch_userinfo(access_token)
      request = Net::HTTP::Get.new(USERINFO_URL)
      request["Authorization"] = "Bearer #{access_token}"
      JSON.parse(perform(USERINFO_URL, request))
    end

    def perform(uri, request)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 10) { |http| http.request(request) }
      raise Error, "Google responded #{response.code}" unless response.is_a?(Net::HTTPSuccess)
      response.body
    end
end
