# frozen_string_literal: true

module Webhooks
  class DodoController < ApplicationController
    skip_before_action :verify_authenticity_token
    skip_before_action :configure_permitted_parameters if defined?(DeviseController)

    def create
      payload = request.body.read

      unless verify_webhook_signature(payload)
        Rails.logger.warn("[Dodo Webhook] Invalid signature")
        head :ok
        return
      end

      event = JSON.parse(payload) rescue {}
      event_type = event["event_type"] || event["type"]

      Rails.logger.info("[Dodo Webhook] Received: #{event_type}")

      begin
        case event_type
        when "subscription.active"
          handle_subscription_active(event)
        when "subscription.renewed"
          handle_subscription_update(event, "active")
        when "subscription.on_hold"
          handle_subscription_update(event, "on_hold")
        when "subscription.cancelled"
          handle_subscription_update(event, "cancelled")
        when "subscription.expired"
          handle_subscription_update(event, "expired")
        when "subscription.failed"
          handle_subscription_update(event, "failed")
        when "payment.succeeded"
          Rails.logger.info("[Dodo Webhook] Payment succeeded: #{event.dig('data', 'payment_id')}")
        when "payment.failed"
          handle_payment_failed(event)
        else
          Rails.logger.info("[Dodo Webhook] Unhandled event: #{event_type}")
        end
      rescue => e
        Rails.logger.error("[Dodo Webhook] Error processing #{event_type}: #{e.message}\n#{e.backtrace&.first(5)&.join("\n")}")
      end

      head :ok
    end

    private

    def verify_webhook_signature(payload)
      secret = ENV["DODO_WEBHOOK_SECRET"]
      return true if secret.blank? # Skip verification if no secret configured

      svix_id = request.headers["svix-id"] || request.headers["webhook-id"]
      svix_timestamp = request.headers["svix-timestamp"] || request.headers["webhook-timestamp"]
      svix_signature = request.headers["svix-signature"] || request.headers["webhook-signature"]

      return false if svix_id.blank? || svix_timestamp.blank? || svix_signature.blank?

      # Svix signature verification
      secret_bytes = Base64.decode64(secret.sub(/^whsec_/, ""))
      to_sign = "#{svix_id}.#{svix_timestamp}.#{payload}"
      expected = Base64.strict_encode64(
        OpenSSL::HMAC.digest("SHA256", secret_bytes, to_sign)
      )

      # svix-signature may contain multiple signatures like "v1,sig1 v1,sig2"
      svix_signature.split(" ").any? do |sig|
        sig_value = sig.sub(/^v1,/, "")
        ActiveSupport::SecurityUtils.secure_compare(expected, sig_value)
      end
    end

    def find_project(event)
      data = event["data"] || {}
      metadata = data["metadata"] || {}
      project_id = metadata["project_id"]

      if project_id.present?
        Project.find_by(id: project_id)
      else
        # Fallback: find by subscription_id
        sub_id = data["subscription_id"] || data["id"]
        Project.find_by(subscription_id: sub_id) if sub_id.present?
      end
    end

    def handle_subscription_active(event)
      project = find_project(event)
      return Rails.logger.warn("[Dodo Webhook] Project not found for subscription.active") unless project

      data = event["data"] || {}
      sub_id = data["subscription_id"] || data["id"]

      project.update(
        subscription_id: sub_id,
        subscription_status: "active",
        payment_status: "paid"
      )

      if project.pending_payment?
        project.mark_paid!
        ContainerProvisionJob.perform_later(project.id, user_id: project.created_by_id)
        Rails.logger.info("[Dodo Webhook] Project #{project.id} marked paid, provisioning started")
      end
    end

    def handle_subscription_update(event, status)
      project = find_project(event)
      return Rails.logger.warn("[Dodo Webhook] Project not found for subscription.#{status}") unless project

      project.update(subscription_status: status)
      Rails.logger.info("[Dodo Webhook] Project #{project.id} subscription status → #{status}")
    end

    def handle_payment_failed(event)
      project = find_project(event)
      return unless project

      project.update(payment_status: "failed")
      Rails.logger.warn("[Dodo Webhook] Payment failed for project #{project.id}")
    end
  end
end
