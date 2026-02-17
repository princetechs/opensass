# frozen_string_literal: true

require "resolv"

class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :confirmable, :trackable, :lockable, :timeoutable,
         :omniauthable, omniauth_providers: [:google_oauth2]

  # Subscription status constants
  SUBSCRIPTION_STATUSES = {
    unverified: 'unverified',
    verified_unsubscribed: 'verified_unsubscribed',
    trial: 'trial',
    active: 'active',
    cancelled: 'cancelled',
    expired: 'expired'
  }.freeze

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
    fentaoba.com newtrea.com tmail.com tmpmail.net tmpmail.org emailfake.com
    crazymailing.com guerrillamail.com mailforspam.com safetymail.info
    tempmailo.com burnermail.io inboxbear.com tempail.com mailsac.com
  ].freeze

  def reject_disposable_email
    domain = email.to_s.split("@").last&.downcase
    return if domain.blank?

    if DISPOSABLE_DOMAINS.include?(domain)
      errors.add(:email, "disposable email addresses are not allowed")
      return
    end

    # Check for no MX records (catches most throwaway domains)
    begin
      mx_records = Resolv::DNS.open { |dns| dns.getresources(domain, Resolv::DNS::Resource::IN::MX) }
      if mx_records.empty?
        errors.add(:email, "does not appear to be a valid email domain")
      end
    rescue StandardError
      # DNS lookup failed — allow through rather than block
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

  validates :subscription_status, inclusion: { in: SUBSCRIPTION_STATUSES.values }, allow_nil: true

  # Override Devise confirm method to set verified status
  def confirm(args = {})
    super(args).tap do |result|
      set_verified_status if result
    end
  end

  # Instance methods
  def full_name
    "#{first_name} #{last_name}".strip
  end

  def admin?
    admin == true
  end

  # Subscription status helpers
  def unverified?
    subscription_status == 'unverified'
  end

  def verified_unsubscribed?
    subscription_status == 'verified_unsubscribed'
  end

  def trial?
    subscription_status == 'trial'
  end

  def active_subscription?
    subscription_status == 'active'
  end

  def cancelled?
    subscription_status == 'cancelled'
  end

  def expired?
    subscription_status == 'expired'
  end

  # Check if user can access the service
  def can_access_service?
    subscription_status.in?(%w[active trial]) || admin?
  end

  # Check if trial is still valid
  def trial_active?
    trial? && trial_ends_at.present? && Time.current < trial_ends_at
  end

  # Check if subscription is still valid
  def subscription_valid?
    active_subscription? && subscription_ends_at.present? && Time.current < subscription_ends_at
  end

  # Start the 24-hour free trial
  def start_trial!
    update!(
      subscription_status: 'trial',
      trial_started_at: Time.current,
      trial_ends_at: 24.hours.from_now
    )
  end

  # Check if trial was already used
  def trial_used?
    trial_started_at.present?
  end

  # Activate subscription after payment
  def activate_subscription!(provider:, customer_id:, duration: 1.month)
    update!(
      subscription_status: 'active',
      subscription_started_at: Time.current,
      subscription_ends_at: duration.from_now,
      payment_provider: provider,
      payment_customer_id: customer_id
    )
  end

  # Cancel subscription (keeps access until end date)
  def cancel_subscription!
    update!(subscription_status: 'cancelled')
  end

  # Mark subscription as expired
  def expire_subscription!
    update!(subscription_status: 'expired')
  end

  # Devise override - only block unconfirmed users
  # Subscription gating is handled per-project, NOT at login
  def active_for_authentication?
    super
  end

  def inactive_message
    if !confirmed?
      :unconfirmed
    else
      super
    end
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

  # Ransackable attributes for ActiveAdmin
  def self.ransackable_attributes(auth_object = nil)
    ["admin", "confirmation_sent_at", "confirmation_token", "confirmed_at", "created_at", 
     "current_sign_in_at", "current_sign_in_ip", "email", "encrypted_password", "failed_attempts",
     "first_name", "id", "last_sign_in_at", "last_sign_in_ip", "last_name", "locked_at",
     "remember_created_at", "reset_password_sent_at", "reset_password_token", "sign_in_count",
     "unconfirmed_email", "unlock_token", "updated_at", "subscription_status", "trial_started_at",
     "trial_ends_at", "subscription_started_at", "subscription_ends_at", "payment_provider",
     "payment_customer_id"]
  end

  def self.ransackable_associations(auth_object = nil)
    ["created_projects", "memberships", "tenants", "user_api_keys"]
  end

  private

  def can_access_service_or_needs_setup?
    # Allow login if they can access service OR if they need to set up payment/trial
    can_access_service? || verified_unsubscribed?
  end

  def set_verified_status
    update(subscription_status: 'verified_unsubscribed') if unverified?
  end
end

