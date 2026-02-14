# frozen_string_literal: true

class IdleReaperJob < ApplicationJob
  queue_as :default

  # Runs 5 minutes after an intent-triggered warm start.
  # If no containers were deployed, stop or terminate the instance.
  def perform(worker_node_id)
    node = WorkerNode.find_by(id: worker_node_id)
    return unless node
    return if node.local?
    return if node.terminated? || node.warm_stopped?

    # If containers are running, this instance is in use — leave it alone
    return if node.container_count > 0

    cloud = Cloud::ProviderFactory.for(node.cloud_provider)
    warm_count = WorkerNode.where(status: "warm_stopped").count

    if warm_count < WarmPoolManager::MINIMUM_WARM
      # Keep this one as the warm spare — just stop it
      cloud.stop_server(node.instance_id)
      node.update!(status: "warm_stopped")
      Rails.logger.info("[IdleReaper] Stopped node ##{node.id} — returned to warm pool")
    else
      # Already have enough warm spares — terminate to save EBS cost
      cloud.destroy_server(node.instance_id)
      node.terminate! if node.may_terminate?
      Rails.logger.info("[IdleReaper] Terminated excess idle node ##{node.id}")
    end
  rescue StandardError => e
    Rails.logger.error("[IdleReaper] Error reaping node ##{worker_node_id}: #{e.message}")
  end
end
