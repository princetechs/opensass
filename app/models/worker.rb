# frozen_string_literal: true

class Worker < ApplicationRecord
  include AASM

  # Associations
  belongs_to :project
  belongs_to :cloud_provider

  # Encryption
  encrypts :ssh_key

  # Validations
  validates :status, presence: true
  validates :instance_id, uniqueness: true, allow_nil: true

  # AASM State Machine
  aasm column: :status do
    state :provisioning, initial: true
    state :running
    state :stopped
    state :terminated
    state :error

    event :mark_running do
      before do
        self.started_at = Time.current
        self.stopped_at = nil
        self.error_message = nil
      end
      transitions from: [:provisioning, :stopped], to: :running
    end

    event :mark_stopped do
      before do
        self.stopped_at = Time.current
      end
      transitions from: :running, to: :stopped
    end

    event :mark_terminated do
      before do
        self.stopped_at = Time.current
      end
      transitions from: [:provisioning, :running, :stopped, :error], to: :terminated
    end

    event :mark_error do
      transitions from: [:provisioning, :running], to: :error
    end
  end

  # Scopes
  scope :active, -> { where(status: %w[provisioning running]) }
  scope :running, -> { where(status: "running") }

  # Heap size based on server RAM
  def node_heap_size_mb
    case size
    when "c7i-flex.large", "CX22" then 1536  # 4GB server
    when "m7i-flex.large", "CX32" then 3072  # 8GB server
    else 1536
    end
  end

  def container_memory_limit
    case size
    when "c7i-flex.large", "CX22" then "3g"
    when "m7i-flex.large", "CX32" then "6g"
    else "3g"
    end
  end
end
