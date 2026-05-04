# frozen_string_literal: true

class PassUpgradeJob < ApplicationJob
  queue_as :default

  # Runs periodically (via cron or recurring schedule).
  # Finds projects on the 7-day pass whose pass has expired,
  # and upgrades their Creem subscription to the Starter plan.
  def perform
    expired_passes = Project.where(server_plan: "pass")
                            .where(subscription_status: "active")
                            .where("pass_expires_at IS NOT NULL AND pass_expires_at <= ?", Time.current)

    expired_passes.find_each do |project|
      upgrade_to_starter(project)
    rescue => e
      Rails.logger.error("[PassUpgradeJob] Failed to upgrade project #{project.id}: #{e.message}")
    end

    Rails.logger.info("[PassUpgradeJob] Processed #{expired_passes.count} expired passes")
  end

  private

  def upgrade_to_starter(project)
    return if project.subscription_id.blank?

    standard_plan = ServerPlan.find("standard")
    return unless standard_plan

    client = Creem::Client.new
    client.upgrade_subscription(
      project.subscription_id,
      standard_plan.creem_product_id
    )

    project.update!(
      server_plan: "standard",
      pass_expires_at: nil
    )

    Rails.logger.info("[PassUpgradeJob] Upgraded project #{project.id} from pass to standard")
  end
end
