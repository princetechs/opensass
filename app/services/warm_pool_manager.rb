# frozen_string_literal: true

class WarmPoolManager
  MINIMUM_WARM = 1

  # Check if warm pool needs replenishing and provision if so
  def ensure_warm_pool!
    warm_count = WorkerNode.where(status: "warm_stopped").count
    starting_count = WorkerNode.where(status: "starting").count

    if (warm_count + starting_count) < MINIMUM_WARM
      provision_warm_instance!
    end
  end

  # Start a stopped warm instance and return it
  # Prefers Hetzner nodes over AWS for cost optimization
  def claim_warm_instance!
    node = WorkerNode.where(status: "warm_stopped")
      .joins(:cloud_provider)
      .order(Arel.sql("CASE cloud_providers.provider_type WHEN 'hetzner' THEN 0 WHEN 'aws' THEN 1 ELSE 2 END"))
      .lock("FOR UPDATE SKIP LOCKED")
      .first

    return nil unless node

    node.start_warm!
    cloud = Cloud::ProviderFactory.for(node.cloud_provider)

    # Start the instance
    cloud.start_server(node.instance_id)

    # Wait for it to be running and get new public IP
    new_ip = wait_until_running(cloud, node.instance_id)
    node.update!(public_ip: new_ip)

    # Wait for SSH to be ready before marking node as ready
    wait_for_ssh(new_ip, node.ssh_user, node.ssh_private_key)

    node.mark_ready!

    Rails.logger.info("[WarmPool] Started warm node ##{node.id} (#{node.cloud_provider.provider_type}/#{node.instance_id}) — IP: #{new_ip}")

    # NOTE: Do NOT replenish here. Replenishment happens after a container
    # is actually deployed (in ContainerProvisionJob) or when the idle reaper
    # stops an unused instance. This prevents double EC2 launches when
    # intent detection speculatively starts a warm instance.

    node
  rescue StandardError => e
    node&.update!(error_message: "Warm start failed: #{e.message}")
    node&.mark_error! if node&.may_mark_error?
    Rails.logger.error("[WarmPool] Failed to start warm node ##{node&.id}: #{e.message}")
    nil
  end

  # Check if there's capacity for at least a Standard plan
  def capacity_available?(min_memory_mb = 1792)
    WorkerNode.where(status: %w[ready])
      .where("total_memory_mb - allocated_memory_mb >= ?", min_memory_mb)
      .where("container_count < max_containers")
      .exists?
  end

  private

  def provision_warm_instance!
    # Prefer Hetzner (cheaper)
    provider = CloudProvider.platform.prefer_hetzner.first
    return unless provider

    instance_type = provider.default_instance_type

    Rails.logger.info("[WarmPool] Provisioning new warm #{provider.provider_type}/#{instance_type}...")

    worker = Workers::NodeProvisioner.call(
      cloud_provider: provider,
      instance_type: instance_type
    )

    # Now stop it — it's ready for instant start later
    cloud = Cloud::ProviderFactory.for(provider)
    cloud.stop_server(worker.instance_id)
    worker.update!(status: "warm_stopped")

    Rails.logger.info("[WarmPool] Warm instance ##{worker.id} (#{provider.provider_type}/#{worker.instance_id}) provisioned and stopped")
    worker
  rescue StandardError => e
    Rails.logger.error("[WarmPool] Failed to provision warm instance: #{e.message}")
    nil
  end

  def wait_for_ssh(ip, ssh_user, ssh_key, timeout: 60)
    return true if Rails.env.test?

    deadline = Time.current + timeout
    last_error = nil
    loop do
      begin
        Net::SSH.start(ip, ssh_user, key_data: [ssh_key], timeout: 5, non_interactive: true, verify_host_key: :never, verify_host_key: :never) do |ssh|
          result = ssh.exec!("echo ok").to_s.strip
          return true if result == "ok"
        end
      rescue => e
        last_error = e
      end
      raise "SSH not ready on #{ip} after #{timeout}s: #{last_error&.message}" if Time.current > deadline
      sleep 5
    end
  end

  def wait_until_running(cloud, instance_id, timeout: 120)
    deadline = Time.current + timeout
    loop do
      info = cloud.server_status(instance_id)
      if info[:status] == "running" && info[:public_ip].present?
        return info[:public_ip]
      end
      raise "Timeout waiting for instance #{instance_id} to start" if Time.current > deadline
      sleep 5
    end
  end
end
