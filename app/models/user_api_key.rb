# frozen_string_literal: true

class UserApiKey < ApplicationRecord
  PROVIDERS = %w[openai anthropic google azure bedrock anthropic_subscription openai_codex].freeze

  # Map our provider names to OpenClaw environment variable names
  API_KEY_ENV_MAPPING = {
    "anthropic" => "ANTHROPIC_API_KEY",
    "openai" => "OPENAI_API_KEY",
    "google" => "GEMINI_API_KEY",
    "azure" => "AZURE_OPENAI_API_KEY",
    "bedrock" => "AWS_ACCESS_KEY_ID",
    "ollama" => nil,
    "anthropic_subscription" => nil,
    "openai_codex" => nil
  }.freeze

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

  # Ransackable attributes for ActiveAdmin
  def self.ransackable_attributes(auth_object = nil)
    ["api_key", "created_at", "enabled", "id", "name", "provider", "updated_at", "user_id"]
  end

  def self.ransackable_associations(auth_object = nil)
    ["user"]
  end
end
