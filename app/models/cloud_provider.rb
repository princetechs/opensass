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
  scope :platform, -> { where(tenant_id: nil).active }
  scope :prefer_hetzner, -> { order(Arel.sql("CASE provider_type WHEN 'hetzner' THEN 0 WHEN 'aws' THEN 1 ELSE 2 END")) }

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

  def default_instance_type(min_memory = 4096)
    case provider_type
    when "aws"
      min_memory > 4096 ? "m7i-flex.large" : "c7i-flex.large"
    when "hetzner"
      min_memory > 4096 ? "cpx31" : (default_size || "cpx21")
    else
      default_size || "cpx21"
    end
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
