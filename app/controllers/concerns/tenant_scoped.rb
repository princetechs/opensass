# frozen_string_literal: true

module TenantScoped
  extend ActiveSupport::Concern

  included do
    before_action :set_current_attributes
    before_action :authenticate_user!
    before_action :ensure_tenant!
    helper_method :current_tenant
  end

  private

  def set_current_attributes
    Current.request_id = request.uuid
    Current.user_agent = request.user_agent
    Current.ip_address = request.ip
    Current.user = current_user if user_signed_in?
  end

  def ensure_tenant!
    return unless user_signed_in?

    unless Current.tenant
      redirect_to new_tenant_path, alert: "Please select or create a tenant."
    end
  end

  def current_tenant
    Current.tenant
  end
end
