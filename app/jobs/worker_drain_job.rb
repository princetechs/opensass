# frozen_string_literal: true

class WorkerDrainJob < ApplicationJob
  queue_as :default

  def perform(worker_node_id)
    worker = WorkerNode.find_by(id: worker_node_id)
    return unless worker
    return if worker.local?
    return if worker.container_count > 0
    return if worker.terminated?

    Rails.logger.info("[WorkerDrain] Terminating empty worker ##{worker.id} (#{worker.instance_id} at #{worker.public_ip})")

    worker.drain! if worker.may_drain?

    begin
      cloud = Cloud::ProviderFactory.for(worker.cloud_provider)
      cloud.destroy_server(worker.instance_id)
      worker.terminate!
      Rails.logger.info("[WorkerDrain] Worker ##{worker.id} terminated successfully")
    rescue => e
      worker.update!(error_message: "Drain failed: #{e.message}")
      Rails.logger.error("[WorkerDrain] Failed to terminate worker ##{worker.id}: #{e.message}")
    end
  end
end
