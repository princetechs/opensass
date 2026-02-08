# frozen_string_literal: true

class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :trackable, :confirmable, :lockable, :timeoutable

  # Associations
  has_many :memberships, dependent: :destroy
  has_many :tenants, through: :memberships
  has_many :created_projects, class_name: "Project", foreign_key: "created_by_id"
  has_many :user_api_keys, dependent: :destroy

  # Validations
  validates :first_name, presence: true, length: { maximum: 50 }
  validates :last_name, presence: true, length: { maximum: 50 }
  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }

  # Instance methods
  def full_name
    "#{first_name} #{last_name}".strip
  end

  def admin?
    admin == true
  end

  # Tenant methods
  def current_tenant
    @current_tenant ||= tenants.first
  end

  def current_tenant=(tenant)
    @current_tenant = tenant
  end

  def member_of?(tenant)
    tenants.include?(tenant)
  end

  def role_in(tenant)
    memberships.find_by(tenant: tenant)&.role
  end

  def owner_of?(tenant)
    role_in(tenant) == "owner"
  end

  def admin_of?(tenant)
    role_in(tenant).in?(%w[owner admin])
  end

  def active_tenants
    tenants.active
  end

  def can_access_project?(project)
    return false unless project
    member_of?(project.tenant)
  end

  # Returns the user's API key for a given provider
  def api_key_for(provider)
    user_api_keys.enabled.find_by(provider: provider)&.api_key
  end
end
