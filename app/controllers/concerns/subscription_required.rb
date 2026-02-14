# frozen_string_literal: true

module SubscriptionRequired
  extend ActiveSupport::Concern

  included do
    before_action :check_subscription_access
  end

  private

  def check_subscription_access
    return if current_user.nil? # Let Devise handle unauthenticated users
    return if current_user.can_access_service?

    if current_user.verified_unsubscribed?
      redirect_to new_subscription_path, 
        alert: 'Please start your free trial or subscribe to access this feature.'
    elsif current_user.trial? && !current_user.trial_active?
      redirect_to new_subscription_path, 
        alert: 'Your free trial has expired. Please subscribe to continue using the service.'
    else
      redirect_to new_subscription_path, 
        alert: 'Your subscription has expired. Please renew to continue.'
    end
  end
end
