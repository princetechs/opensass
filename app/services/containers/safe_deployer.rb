# frozen_string_literal: true

module Containers
  class SafeDeployer < BaseService
    def initialize(project:, user:, worker_node:, plan:, auto_start: true)
      super()
      @project = project
      @user = user
      @worker_node = worker_node
      @plan = plan
      @auto_start = auto_start
    end

    private

    def perform
      validate_inputs!
      
      plan_info = ServerPlan.find(@plan)
      @memory_mb = plan_info&.memory_limit_mb || (@plan == "pro" ? 3584 : 1536)
      @cpus = @plan == "pro" ? 2.0 : 0.75
      @port = Workers::PlacementScheduler.allocate_port(@worker_node)

      build_configuration
      
      if @worker_node.local?
        deploy_local_container
      else
        deploy_remote_container
      end

      create_container_record
      update_worker_allocation
      update_project_status
      
      @result = @container
    end

    def validate_inputs!
      add_error("Project not found") unless @project
      add_error("User not found") unless @user
      add_error("Worker node not found") unless @worker_node
      add_error("Invalid plan") unless %w[pass standard pro].include?(@plan)
      add_error("Project already has a container") if @project&.container.present?
      add_error("Project is not pending") if @project && !@project.pending? && !@project.provisioning?
      raise ActiveRecord::Rollback if errors.any?
    end

    def build_configuration
      result = Containers::ConfigBuilder.call(project: @project, user: @user)
      @config_json = result[:config_json]
      @auth_profiles_json = result[:auth_profiles_json]
      @container_name = generate_container_name
    end

    def generate_container_name
      if @worker_node.local?
        # Sanitize tenant subdomain for use in container names
        subdomain = @project.tenant.subdomain.gsub(/[^a-z0-9-]/, '-')
        "openclaw-#{subdomain}-#{@project.id}"
      else
        "openclaw-#{@project.id}"
      end
    end

    def deploy_local_container
      docker_client = Docker::Client.instance
      
      # Remove existing container if any
      if docker_client.container_exists?(@container_name)
        docker_client.remove(@container_name, force: true)
      end

      # Ensure image exists
      image_name = OpenSass.config.openclaw_image
      unless docker_client.image_exists?(image_name)
        docker_client.pull_image(image_name)
      end

      # Create container with proper configuration
      container = docker_client.create_container(
        name: @container_name,
        image: image_name,
        env: build_environment_variables,
        ports: { "18789/tcp" => @port.to_s },
        memory: "#{@memory_mb}m",
        cpu: @cpus,
        command: ["node", "openclaw.mjs", "gateway", "--bind", "lan", "--port", "18789", "--allow-unconfigured"],
        binds: ["#{@container_name}-data:/home/node/.openclaw"]
      )

      @docker_id = container.id[0..11]

      if @auto_start
        docker_client.start(container.id)
        configure_local_container(container.id)
      end
      
      Rails.logger.info("[SafeDeployer] Local container #{@container_name} deployed successfully")
    end

    def configure_local_container(container_id)
      # Write configuration files using Docker API
      write_container_config(container_id, '/tmp/openclaw-config.json', @config_json)
      
      if @auth_profiles_json.present?
        ensure_directory(container_id, '/home/node/.openclaw/agents/main/agent')
        write_container_config(container_id, '/home/node/.openclaw/agents/main/agent/auth-profiles.json', @auth_profiles_json)
      end

      # Copy config to proper location and set permissions
      copy_and_fix_permissions(container_id)
      setup_telegram_pairing(container_id)

      # Restart to pick up new configuration
      Docker::Client.instance.stop(container_id, timeout: 5)
      Docker::Client.instance.start(container_id)
      
      # Wait for startup
      sleep 3
    end

    def deploy_remote_container
      @container_name = "openclaw-#{@project.id}"

      ssh_with_retry(@worker_node) do |ssh|
        # Create temporary directory for configs
        ssh.exec!("mkdir -p /tmp/openclaw-configs")
        
        # Write configuration files securely
        write_remote_config(ssh, "/tmp/openclaw-configs/#{@container_name}.json", @config_json)
        
        if @auth_profiles_json.present?
          write_remote_config(ssh, "/tmp/openclaw-configs/#{@container_name}-auth.json", @auth_profiles_json)
        end

        # Remove existing container
        ssh.exec!("sudo docker rm -f #{@container_name} 2>/dev/null || true")

        # Pull image if needed
        image_name = "ghcr.io/openclaw/openclaw:latest"
        ssh.exec!("sudo docker pull #{image_name}")

        # Create container using docker run with safe parameters
        create_remote_container(ssh, image_name)
        
        # Configure the remote container
        configure_remote_container(ssh)
      end
      
      @docker_id = @container_name
      Rails.logger.info("[SafeDeployer] Remote container #{@container_name} deployed successfully")
    end

    def create_remote_container(ssh, image_name)
      # Build environment variables safely
      env_vars = build_environment_variables.map { |k, v| "--env '#{k}=#{v.gsub("'", "'\"'\"'")}'" }.join(' ')
      
      # Create container with safe parameter passing
      cmd = [
        "sudo docker run -d",
        "--name '#{@container_name}'",
        "--restart unless-stopped",
        "-p #{@port}:18789",
        "-v '#{@container_name}-data:/home/node/.openclaw'",
        "--memory #{@memory_mb}m",
        "--memory-swap #{@memory_mb * 2}m",
        "--cpus #{@cpus}",
        env_vars,
        "'#{image_name}'",
        "node openclaw.mjs gateway --bind lan --port 18789 --allow-unconfigured"
      ].join(' ')
      
      result = ssh.exec!(cmd)
      raise "Failed to create container: #{result}" unless ssh.exec!("echo $?").strip == "0"
    end

    def configure_remote_container(ssh)
      # Copy configuration files
      ssh.exec!("sudo docker cp /tmp/openclaw-configs/#{@container_name}.json #{@container_name}:/tmp/openclaw-config.json")
      
      if @auth_profiles_json.present?
        ssh.exec!("sudo docker exec #{@container_name} mkdir -p /home/node/.openclaw/agents/main/agent")
        ssh.exec!("sudo docker cp /tmp/openclaw-configs/#{@container_name}-auth.json #{@container_name}:/home/node/.openclaw/agents/main/agent/auth-profiles.json")
      end

      # Fix permissions and copy config
      ssh.exec!("sudo docker exec #{@container_name} chown -R node:node /home/node/.openclaw")
      ssh.exec!("sudo docker exec #{@container_name} cp /tmp/openclaw-config.json /home/node/.openclaw/openclaw.json")
      
      # Setup telegram pairing
      ssh.exec!("sudo docker exec #{@container_name} mkdir -p /home/node/.openclaw/credentials")
      ssh.exec!("echo '{\"version\":1,\"allowFrom\":[]}' | sudo docker exec -i #{@container_name} tee /home/node/.openclaw/credentials/telegram-allowFrom.json > /dev/null")
      ssh.exec!("sudo docker exec #{@container_name} chown -R node:node /home/node/.openclaw")

      # Restart container and wait for it to be ready
      ssh.exec!("sudo docker restart #{@container_name}")
      sleep 5

      # Verify container is running
      status = ssh.exec!("sudo docker inspect -f '{{.State.Running}}' #{@container_name} 2>/dev/null").to_s.strip
      Rails.logger.warn("[SafeDeployer] Remote container #{@container_name} not running after restart") unless status == "true"

      # Cleanup temporary files
      ssh.exec!("rm -rf /tmp/openclaw-configs/#{@container_name}*")
    end

    def write_container_config(container_id, path, content)
      # Use docker cp instead of exec with shell commands
      temp_file = Tempfile.new(['config', '.json'])
      begin
        temp_file.write(content)
        temp_file.close
        
        # Copy file to container
        system("docker", "cp", temp_file.path, "#{container_id}:#{path}")
      ensure
        temp_file.unlink
      end
    end

    def write_remote_config(ssh, path, content)
      # Use heredoc to safely write content
      ssh.exec!("cat > '#{path}' << 'OCEOF'\n#{content}\nOCEOF")
    end

    def build_environment_variables
      {
        "OPENCLAW_GATEWAY_TOKEN" => @project.gateway_token,
        "OPENCLAW_GATEWAY_CONTROLUI_ALLOWINSECUREAUTH" => "true",
        "PROJECT_ID" => @project.id.to_s,
        "TENANT_ID" => @project.tenant_id.to_s,
        "NODE_OPTIONS" => "--max-old-space-size=#{@plan == 'pro' ? 3072 : 1280}",
        "PORT" => "3000"
      }
    end

    def create_container_record
      @container = Container.create!(
        project: @project,
        worker_node: @worker_node,
        docker_id: @docker_id,
        host_port: @port,
        port: @port,
        memory_mb: @memory_mb,
        cpus: @cpus,
        status: @auto_start ? "running" : "created",
        started_at: (@auto_start ? Time.current : nil)
      )
    end

    def update_worker_allocation
      @worker_node.increment!(:allocated_memory_mb, @memory_mb)
      @worker_node.increment!(:allocated_cpus, @cpus)
      @worker_node.increment!(:container_count)
      
      if @worker_node.ready? && (
          @worker_node.allocated_memory_mb + 1536 > @worker_node.total_memory_mb ||
          @worker_node.container_count >= @worker_node.max_containers
        )
        @worker_node.mark_full!
      end
    end

    def update_project_status
      @project.provision! if @project.may_provision?
      @project.start! if @auto_start && @project.may_start?
      Containers::NginxUpdater.call
    end

    # Helper methods for container configuration
    def ensure_directory(container_id, path)
      system("docker", "exec", container_id, "mkdir", "-p", path)
    end

    def copy_and_fix_permissions(container_id)
      system("docker", "exec", container_id, "chown", "-R", "node:node", "/home/node/.openclaw")
      system("docker", "exec", container_id, "cp", "/tmp/openclaw-config.json", "/home/node/.openclaw/openclaw.json")
    end

    def setup_telegram_pairing(container_id)
      system("docker", "exec", container_id, "mkdir", "-p", "/home/node/.openclaw/credentials")
      
      temp_file = Tempfile.new(['telegram-allowFrom', '.json'])
      begin
        temp_file.write('{"version":1,"allowFrom":[]}')
        temp_file.close
        system("docker", "cp", temp_file.path, "#{container_id}:/home/node/.openclaw/credentials/telegram-allowFrom.json")
      ensure
        temp_file.unlink
      end
      
      system("docker", "exec", container_id, "chown", "-R", "node:node", "/home/node/.openclaw")
    end

    # SSH with retry — handles warm start SSH delay and transient failures
    # Retries up to 3 times with 10s backoff between attempts
    def ssh_with_retry(worker_node, max_attempts: 3, backoff: 10, &block)
      attempts = 0
      last_error = nil

      loop do
        attempts += 1
        begin
          return Net::SSH.start(
            worker_node.public_ip, worker_node.ssh_user,
            key_data: [worker_node.ssh_private_key],
            timeout: 30,
            non_interactive: true,
            verify_host_key: :never,
            &block
          )
        rescue Errno::ECONNREFUSED, Net::SSH::ConnectionTimeout, Errno::ETIMEDOUT, Errno::EHOSTUNREACH, Net::SSH::HostKeyMismatch => e
          last_error = e
          if attempts < max_attempts
            Rails.logger.warn("[SafeDeployer] SSH attempt #{attempts}/#{max_attempts} failed for #{worker_node.public_ip}: #{e.class} — retrying in #{backoff}s")
            sleep backoff
          else
            # Mark node as problematic after all retries exhausted
            worker_node.update!(error_message: "SSH unreachable after #{max_attempts} attempts: #{e.message}")
            worker_node.mark_error! if worker_node.may_mark_error?
            raise last_error
          end
        end
      end
    end
  end
end
