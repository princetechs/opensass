# frozen_string_literal: true

class WorkerDrainJob < ApplicationJob
  queue_as :default

  def perform(worker_node_id)
    worker = WorkerNode.find_by(id: worker_node_id)
    return unless worker
    return if worker.local?
    return if worker.container_count > 0
    return if worker.terminated? || worker.warm_stopped?

    cloud = Cloud::ProviderFactory.for(worker.cloud_provider)
    warm_count = WorkerNode.where(status: "warm_stopped").count

    if warm_count < WarmPoolManager::MINIMUM_WARM
      # Keep as warm spare — stop instead of terminate
      Rails.logger.info("[WorkerDrain] Stopping empty worker ##{worker.id} (#{worker.instance_id}) — adding to warm pool")
      worker.drain! if worker.may_drain?

      cloud.stop_server(worker.instance_id)
      worker.update!(
        status: "warm_stopped",
        allocated_memory_mb: 0,
        allocated_cpus: 0.0,
        container_count: 0
      )
      Rails.logger.info("[WorkerDrain] Worker ##{worker.id} stopped and added to warm pool")
    else
      # Already have enough warm spares — terminate
      Rails.logger.info("[WorkerDrain] Terminating empty worker ##{worker.id} (#{worker.instance_id})")
      worker.drain! if worker.may_drain?

      cloud.destroy_server(worker.instance_id)
      worker.terminate!
      Rails.logger.info("[WorkerDrain] Worker ##{worker.id} terminated successfully")
    end
  rescue StandardError => e
    worker&.update!(error_message: "Drain failed: #{e.message}")
    Rails.logger.error("[WorkerDrain] Failed to drain worker ##{worker&.id}: #{e.message}")
  end
end
