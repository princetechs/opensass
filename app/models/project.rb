# frozen_string_literal: true

class Project < ApplicationRecord
  include AASM

  # Associations
  belongs_to :tenant
  belongs_to :created_by, class_name: "User"
  has_one :container, dependent: :destroy
  has_one :worker, dependent: :destroy
  has_many :llm_configs, dependent: :destroy

  # Encryption
  encrypts :gateway_token

  # Validations
  validates :name, presence: true, length: { minimum: 2, maximum: 100 }
  validates :name, uniqueness: { scope: :tenant_id }

  # Server plan
  def server_plan_info
    ServerPlan.find(server_plan) if server_plan.present?
  end

  def dodo_product_id
    server_plan_info&.dodo_product_id
  end

  # Callbacks
  before_create :generate_gateway_token

  # AASM State Machine
  aasm column: :status do
    state :pending_payment, initial: true
    state :pending
    state :provisioning
    state :running
    state :stopped
    state :error

    event :mark_paid do
      transitions from: :pending_payment, to: :pending
    end

    event :provision do
      transitions from: :pending, to: :provisioning
    end

    event :start do
      transitions from: [ :provisioning, :stopped ], to: :running
    end

    event :stop do
      transitions from: :running, to: :stopped
    end

    event :fail do
      transitions from: [ :pending_payment, :pending, :provisioning, :running ], to: :error
    end

    event :recover do
      transitions from: :error, to: :pending
    end
  end

  # Instance methods
  def webchat_url
    return nil unless container&.host_port
    base_domain = ENV.fetch("APP_DOMAIN", "1mins.in")
    scheme = ENV.fetch("APP_SCHEME", "https")
    "#{scheme}://#{name.parameterize}-#{id}.#{base_domain}/?token=#{gateway_token}"
  end

  def api_url
    return nil unless container&.host_port
    base_domain = ENV.fetch("APP_DOMAIN", "1mins.in")
    scheme = ENV.fetch("APP_SCHEME", "https")
    "#{scheme}://#{name.parameterize}-#{id}.#{base_domain}/api?token=#{gateway_token}"
  end

  def storage_path
    Rails.root.join("storage", "tenants", tenant_id.to_s, "projects", id.to_s)
  end

  private

  def generate_gateway_token
    self.gateway_token ||= SecureRandom.hex(32)
  end
end
