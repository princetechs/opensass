# frozen_string_literal: true

module Workers
  class PlacementScheduler
    def self.find_slot(plan)
      # Standard: 1.5GB container + overhead ≈ 1792MB allocation
      # Pro: 3.5GB container + overhead ≈ 3840MB allocation (dedicated server)
      required_memory = plan == "pro" ? 3840 : 1792
      required_cpus = plan == "pro" ? 2.0 : 0.75

      # Find existing worker with capacity (best fit — least free space that still fits)
      worker = WorkerNode.ready
        .where("total_memory_mb - allocated_memory_mb >= ?", required_memory)
        .where("total_cpus - allocated_cpus >= ?", required_cpus)
        .where("container_count < max_containers")
        .order(Arel.sql("(total_memory_mb - allocated_memory_mb) ASC"))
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
      used_ports = Container.where(worker_node: worker_node).where.not(status: "removed").pluck(:port).compact
      base_port = worker_node.local? ? 18790 : 18789
      (base_port..base_port + 20).find { |p| !used_ports.include?(p) }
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
      # Prefer Hetzner (cheaper), fall back to AWS
      provider = CloudProvider.where(tenant_id: nil).active.order(Arel.sql("CASE provider_type WHEN 'hetzner' THEN 0 WHEN 'aws' THEN 1 ELSE 2 END")).first
      raise "No cloud provider configured" unless provider

      # Always launch 4GB servers to pack multiple Standard (2GB) users.
      # c7i-flex.large (4GB, 2 vCPU) fits 2x Standard or 1x Pro.
      # Only launch bigger for Pro plans needing >4GB.
      instance_type = case provider.provider_type
      when "aws"
        min_memory > 4096 ? "m7i-flex.large" : "c7i-flex.large"
      when "hetzner"
        min_memory > 4096 ? "cpx31" : (provider.default_size || "cpx21")
      else
        provider.default_size || "cpx21"
      end

      Workers::NodeProvisioner.call(
        cloud_provider: provider,
        instance_type: instance_type
      )
    end
  end
end
