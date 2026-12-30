class User < ApplicationRecord
  PHONE_FORMAT = /\A\+?\d{7,15}\z/
  DNI_FORMAT = /\A[0-9A-Z]{6,12}\z/

  acts_as_tenant :account

  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :identities, dependent: :destroy

  # superadmin: runs the business (everything an admin can, plus whatever is reserved for the
  #   business's top role later, like managing the team).
  # admin: sets up and runs the business: events, units, approvals, the schedule.
  # operator: front desk. Sees the schedule and decides on spot requests, nothing else.
  # customer: a player.
  # The link emailed at sign-up. A signed token that cannot be forged, expires, and stops
  # working the moment it is used: verifying changes `email_verified_at`, which is part of
  # what the token is bound to. It is also bound to the business and the address.
  generates_token_for :email_verification, expires_in: 2.days do
    Digest::SHA256.hexdigest([ account_id, email_address, email_verified_at&.to_f ].join("|"))
  end

  enum :role, { customer: "customer", operator: "operator", admin: "admin", superadmin: "superadmin" }, default: :customer

  normalizes :email_address, with: ->(e) { e.strip.downcase }
  normalizes :first_name, :last_name, with: ->(n) { n.squish }
  normalizes :phone, with: ->(p) { p.gsub(/[\s().-]/, "") }
  normalizes :dni, with: ->(d) { d.gsub(/[\s.-]/, "").upcase }

  validates :first_name, presence: true
  validates :email_address, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP },
                            uniqueness: { scope: :account_id }
  validates :password, length: { minimum: 8 }, allow_nil: true
  validates :phone, format: { with: PHONE_FORMAT }, allow_blank: true
  validates :dni, format: { with: DNI_FORMAT }, allow_blank: true

  # Signing up with a password, or completing a profile, needs the full set of basic data.
  # Google sign-up creates the user without them (Google doesn't provide phone or DNI) and
  # sends them to complete the profile. Use save(context: :registration) / (context: :profile).
  with_options on: %i[ registration profile ] do
    validates :last_name, :phone, :dni, presence: true
  end

  def full_name
    [ first_name, last_name ].compact_blank.join(" ")
  end

  # What other players may see: first name and the initial of the last name.
  def public_name
    initial = last_name.to_s[0]
    initial ? "#{first_name} #{initial.upcase}." : first_name
  end

  def profile_complete?
    last_name.present? && phone.present? && dni.present?
  end

  def email_verified?
    email_verified_at.present?
  end

  # Marks the address as confirmed. False if it already was.
  def verify_email!
    return false if email_verified?
    update!(email_verified_at: Time.current)
  end

  # Can set up and change things: events, units.
  def manager?
    superadmin? || admin?
  end

  # Works for the business: reaches the admin area (schedule, approvals).
  def team?
    superadmin? || admin? || operator?
  end
end
