# frozen_string_literal: true

class ApiToken < ApplicationRecord
  # Associations
  belongs_to :user
  belongs_to :tenant

  # Validations
  validates :name, presence: true, length: { maximum: 100 }
  validates :token_digest, presence: true, uniqueness: true

  # Scopes
  scope :active, -> { where(revoked_at: nil).where("expires_at IS NULL OR expires_at > ?", Time.current) }
  scope :expired, -> { where("expires_at IS NOT NULL AND expires_at <= ?", Time.current) }
  scope :revoked, -> { where.not(revoked_at: nil) }

  # Class methods
  def self.generate(user:, tenant:, name:, expires_in: nil)
    token = SecureRandom.hex(32)
    api_token = create!(
      user: user,
      tenant: tenant,
      name: name,
      token_digest: Digest::SHA256.hexdigest(token),
      expires_at: expires_in ? Time.current + expires_in : nil
    )
    [api_token, token]
  end

  def self.find_by_token(token)
    return nil if token.blank?

    digest = Digest::SHA256.hexdigest(token)
    find_by(token_digest: digest)
  end

  # Instance methods
  def valid_for_use?
    !revoked? && !expired?
  end

  def revoked?
    revoked_at.present?
  end

  def expired?
    expires_at.present? && expires_at <= Time.current
  end

  def revoke!
    update!(revoked_at: Time.current)
  end

  def touch_last_used!
    update_column(:last_used_at, Time.current)
  end

  def token_preview
    # Can't preview actual token since we only store digest
    "#{name.parameterize}-****"
  end

  # Ransackable attributes for ActiveAdmin
  def self.ransackable_attributes(auth_object = nil)
    ["created_at", "expires_at", "id", "last_used_at", "name", "revoked_at", "tenant_id", 
     "token_digest", "updated_at", "user_id"]
  end

  def self.ransackable_associations(auth_object = nil)
    ["tenant", "user"]
  end
end
