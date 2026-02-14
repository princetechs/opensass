# frozen_string_literal: true

class LlmConfig < ApplicationRecord
  PROVIDERS = %w[openai anthropic google azure bedrock ollama anthropic_subscription openai_codex].freeze

  # Associations
  belongs_to :project

  # Encryption
  encrypts :api_key

  # Validations
  validates :provider, presence: true, inclusion: { in: PROVIDERS }
  validates :llm_model, presence: true

  # Scopes
  scope :enabled, -> { where(enabled: true) }
  scope :primary, -> { where(is_primary: true) }
  scope :for_provider, ->(provider) { where(provider: provider) }

  # Callbacks
  before_save :ensure_single_primary

  # Class methods
  def self.providers
    PROVIDERS
  end

  # Instance methods
  def has_api_key?
    api_key.present?
  end

  def display_name
    "#{provider.titleize} - #{llm_model}"
  end

  private

  def ensure_single_primary
    return unless is_primary? && is_primary_changed?

    project.llm_configs.where.not(id: id).update_all(is_primary: false)
  end

  # Ransackable attributes for ActiveAdmin
  def self.ransackable_attributes(auth_object = nil)
    ["api_key", "created_at", "enabled", "id", "is_primary", "llm_model", "project_id", 
     "provider", "updated_at"]
  end

  def self.ransackable_associations(auth_object = nil)
    ["project"]
  end
end
