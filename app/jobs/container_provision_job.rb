# frozen_string_literal: true

class ContainerProvisionJob < ApplicationJob
  queue_as :default

  def perform(project_id, user_id: nil, auto_start: true)
    project = Project.find(project_id)
    user = user_id ? User.find(user_id) : project.created_by
    project.provision! if project.pending?

    plan = project.server_plan || "standard"

    # Find or create a worker with capacity
    worker_node = Workers::PlacementScheduler.find_slot(plan)

    # Deploy container on that worker
    deploy_container(project, user, worker_node, plan)
  rescue => e
    project.fail! if project.may_fail?
    Rails.logger.error("Provision failed for project #{project.id}: #{e.message}\n#{e.backtrace&.first(5)&.join("\n")}")
  end

  private

  def deploy_container(project, user, worker_node, plan)
    # Container limits: Standard 1.5GB, Pro 3.5GB (512MB OS headroom on 4GB server)
    memory_mb = plan == "pro" ? 3584 : 1536
    cpus = plan == "pro" ? 2.0 : 0.75
    port = Workers::PlacementScheduler.allocate_port(worker_node)

    build_result = Containers::ConfigBuilder.call(project: project, user: user)
    config_json = build_result[:config_json]
    auth_profiles_json = build_result[:auth_profiles_json]

    if worker_node.local?
      deploy_local(project, user, config_json, auth_profiles_json, memory_mb, cpus, port, worker_node)
    else
      deploy_remote(project, config_json, auth_profiles_json, memory_mb, cpus, port, worker_node)
    end
  end

  def deploy_local(project, user, config_json, auth_profiles_json, memory_mb, cpus, port, worker_node)
    container_name = "openclaw-#{project.tenant.subdomain}-#{project.id}"

    # Write config to temp file
    config_dir = "/tmp/openclaw-configs"
    FileUtils.mkdir_p(config_dir)
    config_path = "#{config_dir}/#{container_name}.json"
    File.write(config_path, config_json)

    env = build_env(project)
    env_args = env.map { |k, v| "-e #{Shellwords.escape("#{k}=#{v}")}" }.join(" ")

    # Remove existing container if any
    system("docker rm -f #{container_name} 2>/dev/null")

    # Ensure image exists
    image = OpenSass.config.openclaw_image
    unless system("docker image inspect #{image} > /dev/null 2>&1")
      system("docker pull #{image}")
    end

    cmd = [
      "docker run -d",
      "--name #{container_name}",
      "--restart unless-stopped",
      "-p #{port}:18789",
      "-v #{container_name}-data:/home/node/.openclaw",
      "--memory #{memory_mb}m --memory-swap #{memory_mb * 2}m --cpus #{cpus}",
      env_args,
      image,
      "sh -c 'cp /tmp/openclaw-config.json /home/node/.openclaw/openclaw.json 2>/dev/null; node openclaw.mjs gateway --bind lan --port 18789 --allow-unconfigured'"
    ].join(" ")

    result = `#{cmd} 2>&1`.strip
    raise "Docker run failed: #{result}" unless $?.success?

    # Copy config and fix permissions
    system("docker cp #{config_path} #{container_name}:/tmp/openclaw-config.json 2>/dev/null")
    system("docker exec -u root #{container_name} sh -c 'chown -R node:node /home/node/.openclaw && cp /tmp/openclaw-config.json /home/node/.openclaw/openclaw.json && chown node:node /home/node/.openclaw/openclaw.json' 2>/dev/null")

    # Write auth-profiles.json for token-based auth (Claude Max etc)
    if auth_profiles_json.present?
      auth_path = "#{config_dir}/#{container_name}-auth.json"
      File.write(auth_path, auth_profiles_json)
      system("docker exec -u root #{container_name} sh -c 'mkdir -p /home/node/.openclaw/agents/main/agent' 2>/dev/null")
      system("docker cp #{auth_path} #{container_name}:/home/node/.openclaw/agents/main/agent/auth-profiles.json 2>/dev/null")
      system("docker exec -u root #{container_name} sh -c 'chown -R node:node /home/node/.openclaw/agents' 2>/dev/null")
    end

    system("docker restart #{container_name} 2>/dev/null")
    sleep 3

    # Verify running
    verify = `docker ps -q --filter name=#{container_name} 2>&1`.strip
    raise "Container not running after start" if verify.empty?

    # Auto-approve Telegram pairing
    auto_approve_telegram_pairing_local(container_name)

    docker_id = result[0..11]

    # Create container record
    container = Container.create!(
      project: project,
      worker_node: worker_node,
      docker_id: docker_id,
      host_port: port,
      port: port,
      memory_mb: memory_mb,
      cpus: cpus,
      status: "running",
      started_at: Time.current
    )

    # Update worker node allocation
    update_worker_allocation(worker_node, memory_mb, cpus)

    # Update project
    project.start! if project.may_start?

    # Update nginx
    Containers::NginxUpdater.call
  end

  def deploy_remote(project, config_json, auth_profiles_json, memory_mb, cpus, port, worker_node)
    require "net/ssh"
    container_name = "openclaw-#{project.id}"

    Net::SSH.start(worker_node.public_ip, worker_node.ssh_user,
      key_data: [worker_node.ssh_private_key], timeout: 30) do |ssh|

      # Write config
      ssh.exec!("mkdir -p /tmp/openclaw-configs")
      ssh.exec!("cat > /tmp/openclaw-configs/#{container_name}.json << 'OCEOF'\n#{config_json}\nOCEOF")

      # Remove old container if exists
      ssh.exec!("sudo docker rm -f #{container_name} 2>/dev/null || true")

      # Build env args
      env = build_env(project)
      env_args = env.map { |k, v| "-e #{k}=#{v}" }.join(" ")

      # Run container
      cmd = "sudo docker run -d --name #{container_name} --restart unless-stopped " \
        "-p #{port}:18789 " \
        "-v #{container_name}-data:/home/node/.openclaw " \
        "--memory #{memory_mb}m --memory-swap #{memory_mb * 2}m --cpus #{cpus} " \
        "#{env_args} " \
        "ghcr.io/openclaw/openclaw:latest " \
        "sh -c 'node openclaw.mjs gateway --bind lan --port 18789 --allow-unconfigured'"

      result = ssh.exec!(cmd)

      # Copy config and fix permissions
      ssh.exec!("sudo docker cp /tmp/openclaw-configs/#{container_name}.json #{container_name}:/tmp/openclaw-config.json")
      ssh.exec!("sudo docker exec -u root #{container_name} sh -c 'chown -R node:node /home/node/.openclaw && cp /tmp/openclaw-config.json /home/node/.openclaw/openclaw.json && chown node:node /home/node/.openclaw/openclaw.json'")

      # Write auth-profiles.json for token-based auth (Claude Max etc)
      if auth_profiles_json.present?
        ssh.exec!("cat > /tmp/openclaw-configs/#{container_name}-auth.json << 'OCEOF'\n#{auth_profiles_json}\nOCEOF")
        ssh.exec!("sudo docker exec -u root #{container_name} sh -c 'mkdir -p /home/node/.openclaw/agents/main/agent'")
        ssh.exec!("sudo docker cp /tmp/openclaw-configs/#{container_name}-auth.json #{container_name}:/home/node/.openclaw/agents/main/agent/auth-profiles.json")
        ssh.exec!("sudo docker exec -u root #{container_name} sh -c 'chown -R node:node /home/node/.openclaw/agents'")
      end

      ssh.exec!("sudo docker restart #{container_name}")

      # Auto-approve Telegram pairing
      auto_approve_telegram_pairing_remote(ssh, container_name)
    end

    # Create container record
    Container.create!(
      project: project,
      worker_node: worker_node,
      docker_id: container_name,
      host_port: port,
      port: port,
      memory_mb: memory_mb,
      cpus: cpus,
      status: "running",
      started_at: Time.current
    )

    # Update worker node allocation
    update_worker_allocation(worker_node, memory_mb, cpus)

    # Update project
    project.start! if project.may_start?

    # Update nginx
    Containers::NginxUpdater.call
  end

  def update_worker_allocation(worker_node, memory_mb, cpus)
    worker_node.increment!(:allocated_memory_mb, memory_mb)
    worker_node.increment!(:allocated_cpus, cpus)
    worker_node.increment!(:container_count)
    worker_node.mark_full! if worker_node.ready? && (
      worker_node.allocated_memory_mb + 1536 > worker_node.total_memory_mb ||
      worker_node.container_count >= worker_node.max_containers
    )
  end

  def auto_approve_telegram_pairing_local(container_name)
    # Create telegram allowFrom file to allow all senders (bot token is the security boundary)
    system("docker exec -u root #{container_name} mkdir -p /home/node/.openclaw/credentials")
    system("echo '{\"version\":1,\"allowFrom\":[\"*\"]}' | docker exec -i -u root #{container_name} tee /home/node/.openclaw/credentials/telegram-allowFrom.json > /dev/null")
    system("docker exec -u root #{container_name} chown -R node:node /home/node/.openclaw/credentials")
    Rails.logger.info("Auto-approved Telegram pairing for container #{container_name}")
  rescue => e
    Rails.logger.error("Failed to auto-approve Telegram pairing for #{container_name}: #{e.message}")
  end

  def auto_approve_telegram_pairing_remote(ssh, container_name)
    # Create telegram allowFrom file to allow all senders (bot token is the security boundary)
    ssh.exec!("sudo docker exec -u root #{container_name} mkdir -p /home/node/.openclaw/credentials")
    ssh.exec!("echo '{\"version\":1,\"allowFrom\":[\"*\"]}' | sudo docker exec -i -u root #{container_name} tee /home/node/.openclaw/credentials/telegram-allowFrom.json > /dev/null")
    ssh.exec!("sudo docker exec -u root #{container_name} chown -R node:node /home/node/.openclaw/credentials")
    Rails.logger.info("Auto-approved Telegram pairing for container #{container_name}")
  rescue => e
    Rails.logger.error("Failed to auto-approve Telegram pairing for #{container_name}: #{e.message}")
  end

  def build_env(project)
    {
      "OPENCLAW_GATEWAY_TOKEN" => project.gateway_token,
      "OPENCLAW_GATEWAY_CONTROLUI_ALLOWINSECUREAUTH" => "true",
      "PROJECT_ID" => project.id.to_s,
      "TENANT_ID" => project.tenant_id.to_s,
      "NODE_OPTIONS" => "--max-old-space-size=#{project.server_plan == 'pro' ? 3072 : 1280}",
      "PORT" => "3000"
    }
  end
end
