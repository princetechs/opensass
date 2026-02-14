# frozen_string_literal: true

module Webhooks
  class DodoPaymentsController < ApplicationController
    skip_before_action :verify_authenticity_token
    skip_before_action :authenticate_user!, if: -> { defined?(authenticate_user!) }

    def create
      payload = request.body.read
      sig_header = request.headers['Dodo-Signature'] || request.headers['X-Dodo-Signature']

      unless verify_signature(payload, sig_header)
        Rails.logger.warn "DodoPayments webhook signature verification failed"
        render json: { error: 'Invalid signature' }, status: :unauthorized
        return
      end

      begin
        event = JSON.parse(payload)
        handle_event(event)
        render json: { received: true }, status: :ok
      rescue JSON::ParserError => e
        Rails.logger.error "DodoPayments webhook JSON parse error: #{e.message}"
        render json: { error: 'Invalid JSON' }, status: :bad_request
      rescue StandardError => e
        Rails.logger.error "DodoPayments webhook error: #{e.message}"
        render json: { error: 'Processing error' }, status: :internal_server_error
      end
    end

    private

    def verify_signature(payload, signature)
      return true if Rails.env.development? && signature.blank? # Skip in dev for testing

      return false if signature.blank? || DodoPayments.webhook_secret.blank?

      expected = OpenSSL::HMAC.hexdigest(
        'SHA256',
        DodoPayments.webhook_secret,
        payload
      )

      ActiveSupport::SecurityUtils.secure_compare(expected, signature)
    end

    def handle_event(event)
      event_type = event['type'] || event['event_type']
      data = event['data'] || event

      Rails.logger.info "DodoPayments webhook received: #{event_type}"

      case event_type
      when 'payment.success', 'checkout.session.completed'
        handle_payment_success(data)
      when 'subscription.created'
        handle_subscription_created(data)
      when 'subscription.updated'
        handle_subscription_updated(data)
      when 'subscription.cancelled', 'subscription.canceled'
        handle_subscription_cancelled(data)
      when 'subscription.expired'
        handle_subscription_expired(data)
      when 'payment.failed'
        handle_payment_failed(data)
      else
        Rails.logger.info "Unhandled DodoPayments event type: #{event_type}"
      end
    end

    def handle_payment_success(data)
      user_id = data.dig('metadata', 'user_id') || data['user_id']
      plan_id = data.dig('metadata', 'plan_id') || data['plan_id']
      customer_id = data['customer_id'] || data['customer']
      amount = data['amount'] || data.dig('payment', 'amount') || 7

      user = User.find_by(id: user_id)
      unless user
        Rails.logger.error "DodoPayments: User not found for id #{user_id}"
        return
      end

      duration = plan_duration(plan_id)

      user.activate_subscription!(
        provider: 'dodo_payments',
        customer_id: customer_id,
        duration: duration
      )

      # Update payment tracking fields
      user.update(
        last_payment_at: Time.current,
        subscription_plan_name: plan_name(plan_id),
        subscription_amount: amount.to_d / 100 # Convert cents to dollars if needed
      )

      Rails.logger.info "DodoPayments: Activated subscription for user #{user_id}"
    end

    def handle_subscription_created(data)
      # Subscription created - usually handled by payment.success
      Rails.logger.info "DodoPayments: Subscription created - #{data['subscription_id']}"
    end

    def handle_subscription_updated(data)
      customer_id = data['customer_id'] || data['customer']
      user = User.find_by(payment_customer_id: customer_id)
      
      return unless user

      # Update subscription end date if provided
      if data['current_period_end']
        end_date = Time.parse(data['current_period_end'])
        user.update(subscription_ends_at: end_date)
      end

      Rails.logger.info "DodoPayments: Subscription updated for user #{user.id}"
    end

    def handle_subscription_cancelled(data)
      customer_id = data['customer_id'] || data['customer']
      user = User.find_by(payment_customer_id: customer_id)

      if user
        user.cancel_subscription!
        Rails.logger.info "DodoPayments: Subscription cancelled for user #{user.id}"
      end
    end

    def handle_subscription_expired(data)
      customer_id = data['customer_id'] || data['customer']
      user = User.find_by(payment_customer_id: customer_id)

      if user
        user.expire_subscription!
        Rails.logger.info "DodoPayments: Subscription expired for user #{user.id}"
      end
    end

    def handle_payment_failed(data)
      customer_id = data['customer_id'] || data['customer']
      user = User.find_by(payment_customer_id: customer_id)

      if user
        Rails.logger.warn "DodoPayments: Payment failed for user #{user.id}"
        # Optionally send notification to user about failed payment
      end
    end

    def plan_duration(plan_id)
      case plan_id
      when 'monthly' then 1.month
      when 'yearly' then 1.year
      else 1.month
      end
    end

    def plan_name(plan_id)
      case plan_id
      when 'starter' then 'Starter'
      when 'monthly' then 'Monthly'
      when 'yearly' then 'Yearly'
      else 'Starter'
      end
    end
  end
end
