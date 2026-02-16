# frozen_string_literal: true

module Webhooks
  class CreemController < ApplicationController
    skip_before_action :verify_authenticity_token
    skip_before_action :authenticate_user!, raise: false

    def create
      payload = request.body.read

      unless verify_webhook_signature(payload)
        Rails.logger.warn("[Creem Webhook] Invalid signature")
        head :unauthorized
        return
      end

      event = JSON.parse(payload) rescue {}
      event_type = event["eventType"]

      Rails.logger.info("[Creem Webhook] Received: #{event_type}")

      begin
        case event_type
        when "subscription.paid"
          handle_subscription_paid(event)
        when "subscription.active"
          handle_subscription_active(event)
        when "subscription.canceled", "subscription.scheduled_cancel"
          handle_subscription_canceled(event)
        when "checkout.completed"
          handle_checkout_completed(event)
        else
          Rails.logger.info("[Creem Webhook] Unhandled event: #{event_type}")
        end
      rescue => e
        Rails.logger.error("[Creem Webhook] Error processing #{event_type}: #{e.message}\n#{e.backtrace&.first(5)&.join("\n")}")
      end

      head :ok
    end

    private

    def verify_webhook_signature(payload)
      secret = ENV["CREEM_WEBHOOK_SECRET"]
      return true if secret.blank?

      signature = request.headers["creem-signature"]
      return false if signature.blank?

      expected = OpenSSL::HMAC.hexdigest("SHA256", secret, payload)
      ActiveSupport::SecurityUtils.secure_compare(expected, signature)
    end

    def extract_metadata(event)
      data = event["object"] || event["data"] || {}
      data["metadata"] || {}
    end

    def find_project(event)
      metadata = extract_metadata(event)
      project_id = metadata["project_id"]
      return Project.find_by(id: project_id) if project_id.present?

      data = event["object"] || event["data"] || {}
      sub_id = data["id"]
      Project.find_by(subscription_id: sub_id) if sub_id.present?
    end

    def handle_subscription_paid(event)
      data = event["object"] || event["data"] || {}
      metadata = data["metadata"] || {}
      user_id = metadata["user_id"]
      project_id = metadata["project_id"]
      sub_id = data["id"]

      if user_id.present?
        user = User.find_by(id: user_id)
        if user
          user.activate_subscription!(
            provider: "creem",
            customer_id: data["customer_id"],
            duration: 1.month
          )
          user.update(
            last_payment_at: Time.current,
            subscription_plan_name: plan_name_from_product(data["product_id"]),
            subscription_amount: plan_amount_from_product(data["product_id"])
          )
          Rails.logger.info("[Creem Webhook] Activated subscription for user #{user_id}")
        end
      end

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
            Rails.logger.info("[Creem Webhook] Project #{project.id} marked paid, provisioning started")
          end
        end
      end
    end

    def handle_subscription_active(event)
      # Subscription created — log it, activation handled by subscription.paid
      data = event["object"] || event["data"] || {}
      metadata = data["metadata"] || {}
      Rails.logger.info("[Creem Webhook] Subscription active for user #{metadata['user_id']}")
    end

    def handle_subscription_canceled(event)
      project = find_project(event)
      if project
        project.update(subscription_status: "cancelled")
        Rails.logger.info("[Creem Webhook] Project #{project.id} subscription cancelled")
      end

      metadata = extract_metadata(event)
      if metadata["user_id"].present?
        user = User.find_by(id: metadata["user_id"])
        user&.cancel_subscription!
      end
    end

    def handle_checkout_completed(event)
      data = event["object"] || event["data"] || {}
      metadata = data["metadata"] || {}
      Rails.logger.info("[Creem Webhook] Checkout completed for user #{metadata['user_id']}")
    end

    def plan_name_from_product(product_id)
      case product_id
      when ENV["CREEM_PRODUCT_STANDARD"] then "Starter"
      when ENV["CREEM_PRODUCT_PRO"] then "Pro"
      else "Starter"
      end
    end

    def plan_amount_from_product(product_id)
      case product_id
      when ENV["CREEM_PRODUCT_STANDARD"] then 44.10
      when ENV["CREEM_PRODUCT_PRO"] then 57.20
      else 44.10
      end
    end
  end
end
