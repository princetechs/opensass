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
      polar = Polar::Client.new
      result = polar.create_checkout(
        product_id: plan[:product_id],
        customer_email: current_user.email,
        customer_name: current_user.full_name.presence || current_user.email.split("@").first,
        success_url: success_subscriptions_url,
        metadata: { user_id: current_user.id.to_s, plan_id: plan[:id] }
      )

      checkout_url = result["url"]
      if checkout_url.present?
        redirect_to checkout_url, allow_other_host: true
      else
        redirect_to new_subscription_path, alert: "Could not create checkout session. Please try again."
      end
    rescue Polar::Client::ApiError => e
      Rails.logger.error "Polar checkout failed: #{e.message}"
      redirect_to new_subscription_path, alert: "Payment error: #{e.message}"
    rescue StandardError => e
      Rails.logger.error "Polar error: #{e.message}"
      redirect_to new_subscription_path, alert: "Unable to create payment session. Please try again."
    end
  end

  def success
    # Payment was successful - webhook will handle activation
    @message = 'Payment successful! Your subscription is now active.'
  end

  def cancel
    @message = 'Payment was cancelled. You can try again anytime.'
  end

  private

  def ensure_verified
    unless current_user.confirmed?
      redirect_to root_path, alert: 'Please verify your email first.'
    end
  end

  def subscription_plan
    {
      id: "starter",
      product_id: ENV.fetch("POLAR_PRODUCT_STANDARD", "d2325641-57a5-4305-bbec-1d8715e6e26b"),
      name: "Starter",
      price: 44.10,
      currency: "USD",
      interval: "month",
      duration: 1.month,
      description: "Full access to all features, billed monthly"
    }
  end
end
