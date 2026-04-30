# frozen_string_literal: true

class Project < ApplicationRecord
  include AASM

  AGENT_STACKS = {
    "openclaw" => "OpenClaw",
    "hermes" => "Hermes"
  }.freeze

  # Associations
  belongs_to :tenant
  belongs_to :created_by, class_name: "User"
  has_one :container, dependent: :destroy
  has_many :llm_configs, dependent: :destroy

  # Encryption
  encrypts :gateway_token

  attribute :agent_stack, :string, default: "openclaw"

  # Validations
  validates :name, presence: true, length: { minimum: 2, maximum: 100 }
  validates :name, uniqueness: { scope: :tenant_id }
  validates :agent_stack, inclusion: { in: AGENT_STACKS.keys }

  # Server plan
  def server_plan_info
    ServerPlan.find(server_plan) if server_plan.present?
  end

  def creem_product_id
    server_plan_info&.creem_product_id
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
  def webchat_enabled?
    return false unless openclaw_agent?
    settings&.dig("webchat_enabled") == true
  end

  def openclaw_agent?
    agent_stack == "openclaw"
  end

  def hermes_agent?
    agent_stack == "hermes"
  end

  def agent_stack_label
    AGENT_STACKS.fetch(agent_stack, agent_stack.to_s.humanize)
  end

  def instance_slug
    "#{dns_slug(name)}-#{id}"
  end

  def instance_host
    "#{instance_slug}.#{ENV.fetch("APP_DOMAIN", "1mins.in")}"
  end

  def instance_origin
    "#{ENV.fetch("APP_SCHEME", "https")}://#{instance_host}"
  end

  def webchat_url
    return nil unless container&.host_port && webchat_enabled?
    "#{instance_origin}/?token=#{gateway_token}"
  end

  def api_url
    return nil unless container&.host_port
    return nil if hermes_agent?
    "#{instance_origin}/api?token=#{gateway_token}"
  end

  def hermes_gateway_url
    return nil unless hermes_agent? && container&.host_port
    instance_origin
  end

  def orchestrator_enabled?
    OpenSass.config.orchestrator_enabled
  end

  def orchestrator_deployment_id
    settings&.dig("orchestrator_deployment_id")
  end

  def orchestrator_managed?
    orchestrator_enabled? && orchestrator_deployment_id.present?
  end

  def set_orchestrator_deployment_id!(deployment_id)
    merged = (settings || {}).merge("orchestrator_deployment_id" => deployment_id)
    update!(settings: merged)
  end

  def clear_orchestrator_deployment_id!
    merged = (settings || {}).dup
    merged.delete("orchestrator_deployment_id")
    update!(settings: merged)
  end

  def storage_path
    Rails.root.join("storage", "tenants", tenant_id.to_s, "projects", id.to_s)
  end

  # Ransackable attributes for ActiveAdmin
  def self.ransackable_attributes(auth_object = nil)
    ["created_at", "created_by_id", "description", "id", "name", "status", "tenant_id", "updated_at"]
  end

  def self.ransackable_associations(auth_object = nil)
    ["container", "created_by", "llm_configs", "tenant"]
  end

  private

  def dns_slug(value)
    value.to_s.downcase
         .gsub(/[^a-z0-9-]+/, "-")
         .gsub(/-+/, "-")
         .gsub(/^-|-$/, "")
         .presence || "instance"
  end

  def generate_gateway_token
    self.gateway_token ||= SecureRandom.hex(32)
    self.agent_stack ||= "openclaw"
  end
end
