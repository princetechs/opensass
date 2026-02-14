# frozen_string_literal: true

class Tenant < ApplicationRecord
  # Associations
  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :projects, dependent: :destroy
  has_many :cloud_providers, dependent: :destroy

  # Validations
  validates :name, presence: true, length: { minimum: 2, maximum: 100 }
  validates :subdomain, presence: true,
                        uniqueness: { case_sensitive: false },
                        length: { minimum: 3, maximum: 63 },
                        format: {
                          with: /\A[a-z][a-z0-9-]*[a-z0-9]\z/,
                          message: "must start with a letter, contain only lowercase letters, numbers, and hyphens"
                        }
  validates :plan, inclusion: { in: %w[free starter pro enterprise] }

  # Scopes
  scope :active, -> { where(active: true) }

  # Callbacks
  before_validation :normalize_subdomain

  # Class methods
  def self.plans
    %w[free starter pro enterprise]
  end

  # Instance methods
  def owner
    memberships.find_by(role: "owner")&.user
  end

  def admins
    users.joins(:memberships).where(memberships: { role: %w[owner admin] })
  end

  def trial_active?
    trial_ends_at.present? && trial_ends_at > Time.current
  end

  def trial_expired?
    trial_ends_at.present? && trial_ends_at <= Time.current
  end

  # Ransackable attributes for ActiveAdmin
  def self.ransackable_attributes(auth_object = nil)
    ["active", "created_at", "id", "name", "plan", "settings", "subdomain", "trial_ends_at", "updated_at"]
  end

  def self.ransackable_associations(auth_object = nil)
    ["memberships", "projects", "users"]
  end

  private

  def normalize_subdomain
    self.subdomain = subdomain.to_s.downcase.strip if subdomain.present?
  end
end
