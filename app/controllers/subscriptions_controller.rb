# frozen_string_literal: true

class SubscriptionsController < ApplicationController
  before_action :authenticate_user!
  before_action :ensure_verified, only: [:start_trial, :create]

  def new
    # Show subscription plan and trial option
    @plan = subscription_plan
    @can_start_trial = !current_user.trial_used?
    @trial_active = current_user.trial_active?
    @trial_ends_at = current_user.trial_ends_at if @trial_active
    
    # Subscription status
    @has_active_subscription = current_user.active_subscription?
    @subscription_status = current_user.subscription_status
    @subscription_ends_at = current_user.subscription_ends_at
    @last_payment_at = current_user.last_payment_at
    @subscription_plan_name = current_user.subscription_plan_name
    @subscription_amount = current_user.subscription_amount
  end

  def start_trial
    if current_user.can_access_service?
      redirect_to root_path, alert: 'You already have access to the service.'
      return
    end

    if current_user.trial_used?
      redirect_to new_subscription_path, alert: 'You have already used your free trial. Please subscribe to continue.'
      return
    end

    current_user.start_trial!
    redirect_to root_path, notice: 'Your 24-hour free trial has started! Enjoy exploring the platform.'
  end

  def create
    plan = subscription_plan
    
    begin
      unless DodoPaymentsHelper.configured?
        redirect_to new_subscription_path, alert: 'Payment system is not configured. Please contact support.'
        return
      end

      # Create checkout session using official DodoPayments SDK
      session = DODO_CLIENT.checkout_sessions.create(
        product_cart: [
          { product_id: plan[:product_id], quantity: 1 }
        ],
        return_url: success_subscriptions_url,
        metadata: {
          user_id: current_user.id.to_s,
          plan_id: plan[:id]
        }
      )
      
      redirect_to session.checkout_url, allow_other_host: true
    rescue Dodopayments::Errors::APIError => e
      Rails.logger.error "DodoPayments checkout failed: #{e.message}"
      redirect_to new_subscription_path, alert: "Payment error: #{e.message}"
    rescue StandardError => e
      Rails.logger.error "DodoPayments error: #{e.message}"
      redirect_to new_subscription_path, alert: 'Unable to create payment session. Please try again.'
    end
  end

  def success
    # Payment was successful - webhook will handle activation
    @message = 'Payment successful! Your subscription is now active.'
  end

  def cancel
    unless current_user.subscription_status.in?(%w[active trial])
      redirect_to dashboard_path, alert: "No active subscription to cancel."
      return
    end

    # Cancel via Dodo if they have a payment_customer_id
    if current_user.payment_customer_id.present?
      begin
        dodo = Dodo::Client.new
        dodo.cancel_subscription(current_user.payment_customer_id)
      rescue => e
        Rails.logger.error "[Subscriptions] Dodo cancel failed: #{e.message}"
        # Continue with local cancel even if Dodo fails
      end
    end

    current_user.update!(subscription_status: "cancelled")
    redirect_to dashboard_path, notice: "Your subscription has been cancelled. You'll have access until the end of your billing period."
  end

  private

  def ensure_verified
    unless current_user.confirmed?
      redirect_to root_path, alert: 'Please verify your email first.'
    end
  end

  def subscription_plan
    { 
      id: 'starter', 
      product_id: ENV.fetch('DODO_PRODUCT_ID', 'pdt_0NY8nZ4AvlcVQjFe0fSyv'),
      name: 'Starter', 
      price: 7, 
      currency: 'USD',
      interval: 'month',
      duration: 1.month,
      description: 'Full access to all features, billed monthly'
    }
  end
end
