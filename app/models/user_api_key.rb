# frozen_string_literal: true

class UserApiKey < ApplicationRecord
  PROVIDERS = %w[openai anthropic google azure bedrock].freeze

  # Associations
  belongs_to :user

  # Encryption
  encrypts :api_key

  # Validations
  validates :provider, presence: true, inclusion: { in: PROVIDERS }
  validates :provider, uniqueness: { scope: :user_id, message: "already has a key configured" }
  validates :api_key, presence: true

  # Scopes
  scope :enabled, -> { where(enabled: true) }
  scope :for_provider, ->(provider) { find_by(provider: provider, enabled: true) }

  # Class methods
  def self.providers
    PROVIDERS
  end

  def self.provider_options
    PROVIDERS.map { |p| [ p.titleize, p ] }
  end

  # Instance methods
  def display_name
    name.presence || "#{provider.titleize} Key"
  end

  def masked_key
    return nil unless api_key.present?
    "#{api_key[0..7]}...#{api_key[-4..]}"
  end
end
