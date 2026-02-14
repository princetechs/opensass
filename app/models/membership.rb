# frozen_string_literal: true

class Membership < ApplicationRecord
  # Associations
  belongs_to :user
  belongs_to :tenant

  # Validations
  validates :role, presence: true, inclusion: { in: %w[owner admin member] }
  validates :user_id, uniqueness: { scope: :tenant_id, message: "is already a member of this tenant" }

  # Scopes
  scope :accepted, -> { where.not(accepted_at: nil) }
  scope :pending, -> { where(accepted_at: nil) }
  scope :owners, -> { where(role: "owner") }
  scope :admins, -> { where(role: %w[owner admin]) }

  # Class methods
  def self.roles
    %w[owner admin member]
  end

  # Instance methods
  def accepted?
    accepted_at.present?
  end

  def pending?
    accepted_at.nil?
  end

  def owner?
    role == "owner"
  end

  def admin?
    role.in?(%w[owner admin])
  end

  def accept!
    update!(accepted_at: Time.current)
  end

  # Ransackable attributes for ActiveAdmin
  def self.ransackable_attributes(auth_object = nil)
    ["accepted_at", "created_at", "id", "role", "tenant_id", "updated_at", "user_id"]
  end

  def self.ransackable_associations(auth_object = nil)
    ["tenant", "user"]
  end
end
