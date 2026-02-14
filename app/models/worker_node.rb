# frozen_string_literal: true

class WorkerNode < ApplicationRecord
  include AASM

  # Associations
  belongs_to :cloud_provider, optional: true
  has_many :containers, dependent: :nullify

  # Encryption
  encrypts :ssh_private_key

  # Validations
  validates :instance_id, uniqueness: true, allow_nil: true

  # AASM State Machine
  aasm column: :status do
    state :provisioning, initial: true
    state :ready
    state :full
    state :draining
    state :terminated
    state :error
    state :warm_stopped
    state :starting

    event :mark_ready do
      before { self.error_message = nil }
      transitions from: %i[provisioning full draining error starting], to: :ready
    end

    event :mark_full do
      transitions from: :ready, to: :full
    end

    event :drain do
      transitions from: %i[ready full], to: :draining
    end

    event :terminate do
      transitions from: %i[provisioning ready full draining error warm_stopped starting], to: :terminated
    end

    event :mark_error do
      transitions from: %i[provisioning ready full starting], to: :error
    end

    # Warm pool transitions
    event :warm_stop do
      transitions from: %i[ready draining], to: :warm_stopped
    end

    event :start_warm do
      transitions from: :warm_stopped, to: :starting
    end
  end

  # Scopes
  scope :ready, -> { where(status: "ready") }
  scope :with_capacity, ->(memory_mb, cpus) {
    where("total_memory_mb - allocated_memory_mb >= ?", memory_mb)
      .where("total_cpus - allocated_cpus >= ?", cpus)
  }
  scope :by_best_fit, ->(memory_mb) {
    order(Arel.sql("(total_memory_mb - allocated_memory_mb) ASC"))
  }

  def local?
    public_ip == "127.0.0.1"
  end

  def has_capacity?(memory_mb, cpus)
    (total_memory_mb - allocated_memory_mb) >= memory_mb &&
      (total_cpus - allocated_cpus) >= cpus
  end
end
