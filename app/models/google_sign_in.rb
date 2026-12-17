# Turns a Google profile into a signed-in user of the current business (the tenant).
#
#   1. Known Google account   -> that user.
#   2. Same verified email    -> link Google to the existing user.
#   3. Otherwise              -> create a customer (phone and DNI are collected afterwards).
#
# Google must say the email is verified, or we refuse: otherwise anyone could claim an address.
class GoogleSignIn
  class Rejected < StandardError; end

  PROVIDER = "google".freeze
  Result = Data.define(:user, :created)

  def self.call(profile)
    new(profile).call
  end

  def initialize(profile)
    @profile = profile
  end

  def call
    attempts = 0
    begin
      sign_in
    rescue ActiveRecord::RecordNotUnique
      # Two first-time sign-ins raced; the second one now finds what the first created.
      raise if (attempts += 1) > 1
      retry
    end
  end

  private
    attr_reader :profile

    def sign_in
      if (identity = Identity.find_by(provider: PROVIDER, uid: profile.uid))
        return Result.new(identity.user, false)
      end
      raise Rejected, "Google email is not verified" unless profile.email_verified

      User.transaction(requires_new: true) do
        if (user = User.find_by(email_address: normalized_email))
          Result.new(link(user), false)
        else
          Result.new(create_user, true)
        end
      end
    end

    def link(user)
      unless user.email_verified?
        # This address was registered with a password but never verified. Whoever set that
        # password may not own the mailbox, so it must not survive the real owner arriving.
        user.password = SecureRandom.base58(32)
        user.sessions.destroy_all
      end
      user.email_verified_at ||= Time.current
      user.save!
      user.identities.create!(provider: PROVIDER, uid: profile.uid, email: profile.email)
      user
    end

    def create_user
      User.create!(first_name: profile.first_name, last_name: profile.last_name.presence,
                   email_address: profile.email, password: SecureRandom.base58(32),
                   role: :customer, email_verified_at: Time.current).tap do |user|
        user.identities.create!(provider: PROVIDER, uid: profile.uid, email: profile.email)
      end
    end

    def normalized_email
      profile.email.strip.downcase
    end
end
