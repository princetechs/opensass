# frozen_string_literal: true

class Container < ApplicationRecord
  include AASM

  # Associations
  belongs_to :project
  belongs_to :worker_node, optional: true

  # Validations
  validates :docker_id, uniqueness: true, allow_nil: true
  validates :host_port, uniqueness: { scope: :worker_node_id }, allow_nil: true

  # AASM State Machine
  aasm column: :status do
    state :created, initial: true
    state :running
    state :stopped
    state :error
    state :removed

    event :start do
      before do
        self.started_at = Time.current
        self.stopped_at = nil
      end
      transitions from: [ :created, :stopped ], to: :running
    end

    event :stop do
      before do
        self.stopped_at = Time.current
      end
      transitions from: :running, to: :stopped
    end

    event :fail do
      transitions from: [ :created, :running ], to: :error
    end

    event :remove do
      transitions from: [ :created, :stopped, :error ], to: :removed
    end

    event :restart do
      before do
        self.started_at = Time.current
        self.stopped_at = nil
      end
      transitions from: :running, to: :running
    end
  end

  # Scopes
  scope :running, -> { where(status: "running") }
  scope :stopped, -> { where(status: "stopped") }
  scope :removable, -> { where(status: %w[stopped error]).where("stopped_at < ?", 7.days.ago) }

  # Instance methods
  def uptime
    return nil unless running? && started_at
    Time.current - started_at
  end

  def uptime_formatted
    seconds = uptime&.to_i
    return "N/A" unless seconds

    days = seconds / 86400
    hours = (seconds % 86400) / 3600
    minutes = (seconds % 3600) / 60

    if days > 0
      "#{days}d #{hours}h"
    elsif hours > 0
      "#{hours}h #{minutes}m"
    else
      "#{minutes}m"
    end
  end

  def healthy?
    health_status == "healthy"
  end

  def update_health(status)
    update!(
      health_status: status,
      last_health_check: Time.current
    )
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.error "[Container##{id}] Failed to update health status: #{e.message}"
    false
  end

  # Generate a user-friendly container name based on project
  def docker_name
    # Try to get the actual container name from Docker if we have the ID
    if docker_id.present?
      begin
        container = Docker::Container.get(docker_id)
        name = container.info.dig("Name")
        return name.sub(/^\//, "") if name.present?
      rescue Docker::Error::NotFoundError, StandardError
        # Fall back to generated name
      end
    end

    # Generate a name based on project info
    return "openclaw-#{project.tenant.subdomain}-#{project_id}" if project&.tenant&.subdomain
    "openclaw-container-#{project_id}"
  end

  # Get the container's docker name for pairing operations
  def container_docker_name
    if worker_node&.local?
      "openclaw-#{project.tenant.subdomain}-#{project.id}"
    else
      "openclaw-#{project.id}"
    end
  end

  # Ransackable attributes for ActiveAdmin
  def self.ransackable_attributes(auth_object = nil)
    ["created_at", "docker_id", "health_status", "host_port", "id", "image_name", "last_health_check", 
     "project_id", "started_at", "status", "stopped_at", "updated_at"]
  end

  def self.ransackable_associations(auth_object = nil)
    ["project"]
  end
end
