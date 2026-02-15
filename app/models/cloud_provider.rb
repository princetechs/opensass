# frozen_string_literal: true

class CloudProvider < ApplicationRecord
  # Associations
  belongs_to :tenant, optional: true
  has_many :workers, dependent: :restrict_with_error

  # Encryption
  encrypts :api_credentials

  # Validations
  validates :name, presence: true, uniqueness: { scope: :tenant_id }
  validates :provider_type, presence: true, inclusion: { in: %w[aws hetzner] }
  validates :region, presence: true

  # Scopes
  scope :active, -> { where(active: true) }

  # Config accessors for common settings
  def ami_id
    config&.dig("ami_id")
  end

  def security_group_ids
    config&.dig("security_group_ids") || []
  end

  def subnet_id
    config&.dig("subnet_id")
  end

  def key_pair_name
    config&.dig("key_pair_name")
  end

  def ssh_user
    config&.dig("ssh_user") || default_ssh_user
  end

  def parsed_credentials
    return {} unless api_credentials.present?
    
    begin
      JSON.parse(api_credentials)
    rescue JSON::ParserError => e
      Rails.logger.warn "[CloudProvider##{id}] Invalid JSON credentials: #{e.message}"
      {}
    end
  end

  private

  def default_ssh_user
    case provider_type
    when "aws" then "ec2-user"
    when "hetzner" then "root"
    else "root"
    end
  end
end
