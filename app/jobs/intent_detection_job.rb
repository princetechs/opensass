# frozen_string_literal: true

class IntentDetectionJob < ApplicationJob
  queue_as :default

  # Fired when a user visits the "New Project" page.
  # If no capacity exists, starts a warm-pool instance so it's ready by payment time.
  def perform(user_id)
    manager = WarmPoolManager.new

    # Already have capacity? Nothing to do.
    return if manager.capacity_available?

    # Another intent already triggered a warm start? Don't double-start.
    return if WorkerNode.where(status: "starting").exists?

    # Try to start a warm instance
    node = manager.claim_warm_instance!

    if node
      Rails.logger.info("[IntentDetection] Started warm node ##{node.id} for user ##{user_id}")
      # Schedule reaper — if no container deployed in 5 min, stop/terminate it
      IdleReaperJob.set(wait: 5.minutes).perform_later(node.id)
    else
      # No warm instance available. Don't cold-provision speculatively —
      # that's expensive and the user might not even create a project.
      # Cold provisioning will happen on-demand in ContainerProvisionJob.
      Rails.logger.info("[IntentDetection] No warm instance available for user ##{user_id}")
    end
  end
end
