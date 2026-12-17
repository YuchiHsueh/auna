class User < ApplicationRecord
  PHONE_FORMAT = /\A\+?\d{7,15}\z/
  DNI_FORMAT = /\A[0-9A-Z]{6,12}\z/

  acts_as_tenant :account

  has_secure_password
  has_many :sessions, dependent: :destroy
  has_many :identities, dependent: :destroy

  enum :role, { customer: "customer", staff: "staff", admin: "admin", owner: "owner" }, default: :customer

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

  def profile_complete?
    last_name.present? && phone.present? && dni.present?
  end

  def email_verified?
    email_verified_at.present?
  end

  def manager?
    owner? || admin?
  end
end
