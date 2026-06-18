# frozen_string_literal: true

module Workers
  class PlacementScheduler
    def self.find_slot(plan)
      # Standard: 1.5GB container + overhead ≈ 1792MB allocation
      # Pro: 3.5GB container + overhead ≈ 3840MB allocation (dedicated server)
      required_memory = plan == "pro" ? 3840 : 1792
      required_cpus = plan == "pro" ? 2.0 : 0.75

      local_worker = WorkerNode.ready
        .where(public_ip: "127.0.0.1")
        .where("total_memory_mb - allocated_memory_mb >= ?", required_memory)
        .where("total_cpus - allocated_cpus >= ?", required_cpus)
        .where("container_count < max_containers")
        .order(Arel.sql("(total_memory_mb - allocated_memory_mb) ASC"))
        .lock("FOR UPDATE SKIP LOCKED")
        .first

      return local_worker if local_worker

      # Find existing remote worker with capacity (prefer Hetzner, then best-fit)
      worker = WorkerNode.ready
        .joins(:cloud_provider)
        .where("total_memory_mb - allocated_memory_mb >= ?", required_memory)
        .where("total_cpus - allocated_cpus >= ?", required_cpus)
        .where("container_count < max_containers")
        .order(
          Arel.sql("CASE cloud_providers.provider_type WHEN 'hetzner' THEN 0 WHEN 'aws' THEN 1 ELSE 2 END"),
          Arel.sql("(total_memory_mb - allocated_memory_mb) ASC")
        )
        .lock("FOR UPDATE SKIP LOCKED")
        .first

      return worker if worker

      # No active room — try to start a warm-pool instance
      warm_worker = start_warm_instance
      return warm_worker if warm_worker

      # Last resort — cold provision a new worker
      launch_new_worker(required_memory)
    end

    def self.allocate_port(worker_node)
      used_ports = Container.where(worker_node: worker_node).where.not(status: "removed").pluck(:host_port).compact
      (20_000..30_000).find { |port| !used_ports.include?(port) }
    end

    def self.start_warm_instance
      manager = WarmPoolManager.new
      node = manager.claim_warm_instance!
      return nil unless node

      Rails.logger.info("[PlacementScheduler] Started warm instance ##{node.id}")
      node
    rescue StandardError => e
      Rails.logger.warn("[PlacementScheduler] Failed to start warm instance: #{e.message}")
      nil
    end

    def self.launch_new_worker(min_memory)
      provider = CloudProvider.platform.prefer_hetzner.first
      raise "No cloud provider configured" unless provider

      instance_type = provider.default_instance_type(min_memory)

      Workers::NodeProvisioner.call(
        cloud_provider: provider,
        instance_type: instance_type
      )
    end
  end
end
