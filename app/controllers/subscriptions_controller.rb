# frozen_string_literal: true

class SubscriptionsController < ApplicationController
  before_action :authenticate_user!

  def new
    @plans = ServerPlan.for_subscribers
    @pass_plan = ServerPlan.pass_plan
    @monthly_plans = ServerPlan.monthly_plans

    @has_active_subscription = current_user.active_subscription?
    @subscription_status = current_user.subscription_status
    @subscription_ends_at = current_user.subscription_ends_at
    @last_payment_at = current_user.last_payment_at
    @subscription_plan_name = current_user.subscription_plan_name
    @subscription_amount = current_user.subscription_amount
  end

  def create
    plan_id = params[:plan_id]
    plan = ServerPlan.find(plan_id)

    unless plan
      redirect_to new_subscription_path, alert: "Invalid plan selected."
      return
    end

    begin
      creem = Creem::Client.new
      result = creem.create_checkout(
        product_id: plan.creem_product_id,
        success_url: success_subscriptions_url,
        metadata: { user_id: current_user.id.to_s, plan_id: plan.id }
      )

      checkout_url = result["checkout_url"] || result["url"]
      if checkout_url.present?
        redirect_to checkout_url, allow_other_host: true
      else
        redirect_to new_subscription_path, alert: "Could not create checkout session. Please try again."
      end
    rescue Creem::Client::ApiError => e
      Rails.logger.error "Creem checkout failed: #{e.message}"
      redirect_to new_subscription_path, alert: "Payment error: #{e.message}"
    rescue StandardError => e
      Rails.logger.error "Creem error: #{e.message}"
      redirect_to new_subscription_path, alert: "Unable to create payment session. Please try again."
    end
  end

  def success
    @message = "Payment successful! Your subscription is now active."
  end

  def cancel
    @message = "Payment was cancelled. You can try again anytime."
  end
end
