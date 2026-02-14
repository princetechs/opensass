# frozen_string_literal: true

class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :confirmable, :trackable, :lockable, :timeoutable,
         :omniauthable, omniauth_providers: [:google_oauth2]

  # Associations
  has_many :memberships, dependent: :destroy
  has_many :tenants, through: :memberships
  has_many :created_projects, class_name: "Project", foreign_key: "created_by_id"
  has_many :user_api_keys, dependent: :destroy

  # Validations
  validates :first_name, presence: true, length: { maximum: 50 }
  validates :last_name, length: { maximum: 50 }
  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }
  validate :reject_disposable_email, on: :create, unless: :oauth_user?

  DISPOSABLE_DOMAINS = %w[
    tempmail.com tempmail.net temp-mail.org guerrillamail.com guerrillamailblock.com
    mailinator.com yopmail.com throwaway.email dispostable.com sharklasers.com
    guerrillamail.info grr.la guerrillamail.biz guerrillamail.de guerrillamail.net
    zoemail.org trashmail.com trashmail.me trashmail.net muhaos.com mailnesia.com
    maildrop.cc discard.email fakeinbox.com tempinbox.com mailcatch.com
    tempr.email temp-mail.io emailondeck.com 10minutemail.com minutemail.com
    getairmail.com mailnull.com spamgourmet.com mytemp.email mohmal.com
  ].freeze

  def reject_disposable_email
    domain = email.to_s.split("@").last&.downcase
    if DISPOSABLE_DOMAINS.include?(domain)
      errors.add(:email, "disposable email addresses are not allowed")
    end
  end

  # OAuth
  def self.from_omniauth(auth)
    where(provider: auth.provider, uid: auth.uid).first_or_create do |user|
      user.email = auth.info.email
      user.password = Devise.friendly_token[0, 20]
      user.first_name = auth.info.first_name || auth.info.name&.split(" ")&.first || "User"
      user.last_name = auth.info.last_name || auth.info.name&.split(" ")&.last || ""
      user.confirmed_at = Time.current if user.respond_to?(:confirmed_at)
    end
  end

  def oauth_user?
    provider.present?
  end

  # Instance methods
  def full_name
    "#{first_name} #{last_name}".strip
  end

  def admin?
    admin == true
  end

  # Tenant methods
  def current_tenant
    @current_tenant ||= tenants.first
  end

  def current_tenant=(tenant)
    @current_tenant = tenant
  end

  def member_of?(tenant)
    tenants.include?(tenant)
  end

  def role_in(tenant)
    memberships.find_by(tenant: tenant)&.role
  end

  def owner_of?(tenant)
    role_in(tenant) == "owner"
  end

  def admin_of?(tenant)
    role_in(tenant).in?(%w[owner admin])
  end

  def active_tenants
    tenants.active
  end

  def can_access_project?(project)
    return false unless project
    member_of?(project.tenant)
  end

  # Returns the user's API key for a given provider
  def api_key_for(provider)
    user_api_keys.enabled.find_by(provider: provider)&.api_key
  end
end
