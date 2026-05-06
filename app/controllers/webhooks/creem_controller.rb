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
        when "subscription.upgraded"
          handle_subscription_upgraded(event)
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
      product_id = data["product_id"] || data.dig("product", "id")

      plan = resolve_plan(product_id)

      activate_user_subscription(user_id: user_id, plan: plan, customer_id: data["customer_id"])

      if project_id.present?
        project = Project.find_by(id: project_id)
        if project
          project.update(
            subscription_id: sub_id,
            subscription_status: "active",
            payment_status: "paid",
            server_plan: plan&.id || project.server_plan,
            pass_expires_at: plan&.pass? ? plan.pass_days.days.from_now : nil
          )
          mark_project_paid_and_provision(project)
        end
      end
    end

    def handle_subscription_active(event)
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

    def handle_subscription_upgraded(event)
      data = event["object"] || event["data"] || {}
      metadata = data["metadata"] || {}
      product_id = data["product_id"] || data.dig("product", "id")
      plan = resolve_plan(product_id)

      project = find_project(event)
      if project && plan
        project.update(
          server_plan: plan.id,
          pass_expires_at: nil,
          subscription_status: "active"
        )
        Rails.logger.info("[Creem Webhook] Project #{project.id} upgraded to #{plan.id}")
      end

      if metadata["user_id"].present?
        user = User.find_by(id: metadata["user_id"])
        if user
          user.update(
            subscription_plan_name: plan&.display_name,
            subscription_amount: plan&.price_dollars
          )
        end
      end
    end

    def handle_checkout_completed(event)
      data = event["object"] || event["data"] || {}
      metadata = data["metadata"] || {}
      product_id = data["product_id"] || data.dig("product", "id")
      plan = resolve_plan(product_id)
      project = find_project(event)

      Rails.logger.info("[Creem Webhook] Checkout completed for user #{metadata['user_id']}")

      activate_user_subscription(
        user_id: metadata["user_id"],
        plan: plan,
        customer_id: data["customer_id"]
      )

      unless project
        Rails.logger.warn("[Creem Webhook] Checkout completed but no project found for checkout #{data['id']}")
        return
      end

      updates = {
        payment_status: "paid",
        server_plan: plan&.id || project.server_plan,
        pass_expires_at: plan&.pass? ? plan.pass_days.days.from_now : nil
      }
      updates[:checkout_session_id] = data["id"] if data["id"].present?
      updates[:subscription_id] = data["subscription_id"] if data["subscription_id"].present?
      updates[:subscription_status] = "active" if data["subscription_id"].present?
      project.update(updates)

      mark_project_paid_and_provision(project)
    end

    def activate_user_subscription(user_id:, plan:, customer_id: nil)
      return unless user_id.present?

      user = User.find_by(id: user_id)
      return unless user

      duration = plan&.pass? ? plan.pass_days.days : 1.month
      user.activate_subscription!(
        provider: "creem",
        customer_id: customer_id,
        duration: duration
      )
      user.update(
        last_payment_at: Time.current,
        subscription_plan_name: plan&.display_name || "Starter",
        subscription_amount: plan ? plan.price_dollars : 6.99
      )
      Rails.logger.info("[Creem Webhook] Activated #{plan&.id || 'unknown'} for user #{user_id}")
    end

    def mark_project_paid_and_provision(project)
      if project.pending_payment?
        project.mark_paid!
        ContainerProvisionJob.perform_later(project.id, user_id: project.created_by_id)
        Rails.logger.info("[Creem Webhook] Project #{project.id} marked paid, provisioning started")
      else
        Rails.logger.info("[Creem Webhook] Project #{project.id} already processed (status=#{project.status}, payment_status=#{project.payment_status})")
      end
    end

    def resolve_plan(product_id)
      return nil if product_id.blank?
      ServerPlan.find_by_creem_product(product_id)
    end
  end
end
