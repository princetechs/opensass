# frozen_string_literal: true

module Webhooks
  class PolarController < ApplicationController
    skip_before_action :verify_authenticity_token
    skip_before_action :authenticate_user!, raise: false

    def create
      payload = request.body.read

      unless verify_webhook_signature(payload)
        Rails.logger.warn("[Polar Webhook] Invalid signature")
        head :unauthorized
        return
      end

      event = JSON.parse(payload) rescue {}
      event_type = event["type"]

      Rails.logger.info("[Polar Webhook] Received: #{event_type}")

      begin
        case event_type
        when "subscription.active"
          handle_subscription_active(event)
        when "subscription.canceled"
          handle_subscription_canceled(event)
        when "subscription.revoked"
          handle_subscription_revoked(event)
        when "checkout.updated"
          handle_checkout_updated(event)
        else
          Rails.logger.info("[Polar Webhook] Unhandled event: #{event_type}")
        end
      rescue => e
        Rails.logger.error("[Polar Webhook] Error processing #{event_type}: #{e.message}\n#{e.backtrace&.first(5)&.join("\n")}")
      end

      head :ok
    end

    private

    def verify_webhook_signature(payload)
      secret = ENV["POLAR_WEBHOOK_SECRET"]
      return true if secret.blank?

      msg_id = request.headers["webhook-id"]
      timestamp = request.headers["webhook-timestamp"]
      signature_header = request.headers["webhook-signature"]

      return false if msg_id.blank? || timestamp.blank? || signature_header.blank?

      # Decode secret: if prefixed with whsec_, strip and base64-decode; otherwise use raw
      secret_bytes = if secret.start_with?("whsec_")
        Base64.decode64(secret.sub("whsec_", ""))
      else
        secret.bytes.pack("C*")
      end

      signed_content = "#{msg_id}.#{timestamp}.#{payload}"
      expected = Base64.strict_encode64(
        OpenSSL::HMAC.digest("SHA256", secret_bytes, signed_content)
      )

      # webhook-signature may contain multiple sigs like "v1,sig1 v1,sig2"
      signature_header.split(" ").any? do |sig|
        sig_value = sig.sub(/^v1,/, "")
        ActiveSupport::SecurityUtils.secure_compare(expected, sig_value)
      end
    end

    def extract_metadata(event)
      data = event["data"] || {}
      data["metadata"] || {}
    end

    def find_project(event)
      metadata = extract_metadata(event)
      project_id = metadata["project_id"]
      return Project.find_by(id: project_id) if project_id.present?

      # Fallback: find by subscription_id
      data = event["data"] || {}
      sub_id = data["id"]
      Project.find_by(subscription_id: sub_id) if sub_id.present?
    end

    def handle_subscription_active(event)
      data = event["data"] || {}
      metadata = data["metadata"] || {}
      user_id = metadata["user_id"]
      project_id = metadata["project_id"]
      sub_id = data["id"]

      # Update user subscription if user_id present
      if user_id.present?
        user = User.find_by(id: user_id)
        if user
          user.activate_subscription!(
            provider: "polar",
            customer_id: data.dig("customer", "id") || data["customer_id"],
            duration: 1.month
          )
          user.update(
            last_payment_at: Time.current,
            subscription_plan_name: plan_name_from_product(data["product_id"]),
            subscription_amount: plan_amount_from_product(data["product_id"])
          )
          Rails.logger.info("[Polar Webhook] Activated subscription for user #{user_id}")
        end
      end

      # Update project if project_id present
      if project_id.present?
        project = Project.find_by(id: project_id)
        if project
          project.update(
            subscription_id: sub_id,
            subscription_status: "active",
            payment_status: "paid"
          )
          if project.pending_payment?
            project.mark_paid!
            ContainerProvisionJob.perform_later(project.id, user_id: project.created_by_id)
            Rails.logger.info("[Polar Webhook] Project #{project.id} marked paid, provisioning started")
          end
        end
      end
    end

    def handle_subscription_canceled(event)
      project = find_project(event)
      if project
        project.update(subscription_status: "cancelled")
        Rails.logger.info("[Polar Webhook] Project #{project.id} subscription cancelled")
      end

      metadata = extract_metadata(event)
      if metadata["user_id"].present?
        user = User.find_by(id: metadata["user_id"])
        user&.cancel_subscription!
      end
    end

    def handle_subscription_revoked(event)
      project = find_project(event)
      if project
        project.update(subscription_status: "expired", payment_status: "expired")
        # Stop container if running
        if project.container&.status == "running"
          Containers::Destroyer.call(container: project.container) rescue nil
        end
        Rails.logger.info("[Polar Webhook] Project #{project.id} subscription revoked")
      end

      metadata = extract_metadata(event)
      if metadata["user_id"].present?
        user = User.find_by(id: metadata["user_id"])
        user&.expire_subscription!
      end
    end

    def handle_checkout_updated(event)
      data = event["data"] || {}
      return unless data["status"] == "succeeded"

      metadata = data["metadata"] || {}
      Rails.logger.info("[Polar Webhook] Checkout succeeded for user #{metadata['user_id']}")
    end

    def plan_name_from_product(product_id)
      case product_id
      when ENV["POLAR_PRODUCT_STANDARD"] then "Starter"
      when ENV["POLAR_PRODUCT_PRO"] then "Pro"
      else "Starter"
      end
    end

    def plan_amount_from_product(product_id)
      case product_id
      when ENV["POLAR_PRODUCT_STANDARD"] then 44.10
      when ENV["POLAR_PRODUCT_PRO"] then 57.20
      else 44.10
      end
    end
  end
end
