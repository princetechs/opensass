# frozen_string_literal: true

module Workers
  class PlacementScheduler
    def self.find_slot(plan)
      required_memory = plan == "pro" ? 4096 : 2048
      required_cpus = plan == "pro" ? 2.0 : 1.0

      # Find existing worker with capacity (best fit — least free space that still fits)
      worker = WorkerNode.ready
        .where("total_memory_mb - allocated_memory_mb >= ?", required_memory)
        .where("total_cpus - allocated_cpus >= ?", required_cpus)
        .where("container_count < max_containers")
        .order(Arel.sql("(total_memory_mb - allocated_memory_mb) ASC"))
        .lock("FOR UPDATE SKIP LOCKED")
        .first

      return worker if worker

      # No room — launch a new worker
      launch_new_worker(required_memory)
    end

    def self.allocate_port(worker_node)
      used_ports = Container.where(worker_node: worker_node).where.not(status: "removed").pluck(:port).compact
      base_port = worker_node.local? ? 18790 : 18789
      (base_port..base_port + 20).find { |p| !used_ports.include?(p) }
    end

    def self.launch_new_worker(min_memory)
      provider = CloudProvider.where(tenant_id: nil).active.first
      raise "No cloud provider configured" unless provider

      # Use cheapest viable instance per plan:
      # Standard (≤2GB) → t3.small (free tier eligible, 2GB RAM, 1 container)
      # Pro (>4GB)       → c7i-flex.large (3.7GB RAM, 2 containers)
      instance_type = if min_memory > 4096
        provider.provider_type == "aws" ? "m7i-flex.large" : "CX32"
      elsif min_memory > 2048
        provider.provider_type == "aws" ? "c7i-flex.large" : "CX22"
      else
        provider.provider_type == "aws" ? "t3.small" : "CX22"
      end

      Workers::NodeProvisioner.call(
        cloud_provider: provider,
        instance_type: instance_type
      )
    end
  end
end
