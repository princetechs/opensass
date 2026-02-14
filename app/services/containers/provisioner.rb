# frozen_string_literal: true

module Containers
  class Provisioner < BaseService
    def initialize(project:, user: nil)
      super()
      @project = project
      @user = user
    end

    def call
      result = super
      Containers::NginxUpdater.call if @update_nginx
      result
    end

    private

    def perform
      validate_project!
      @project.provision! if @project.pending?

      port = allocate_port
      config_json = build_config_json
      container_id = create_docker_container(port, config_json)

      @result = create_container_record(container_id, port)
      # Mark as running immediately since Docker container is up
      @result.update!(status: "running", started_at: Time.current)
      @project.start! if @project.may_start?
      @update_nginx = true
    rescue StandardError => e
      @project.fail! if @project.may_fail?
      add_error(e.message)
      raise ActiveRecord::Rollback
    end

    def validate_project!
      add_error("Project already has a container") if @project.container.present?
      add_error("Project must be pending") unless @project.pending? || @project.provisioning?
      raise ActiveRecord::Rollback if errors.any?
    end

    def allocate_port
      PortAllocator.allocate
    end

    def create_docker_container(port, config_json)
      ensure_image_exists

      container_name = "openclaw-#{@project.tenant.subdomain}-#{@project.id}"

      # Write config to a temp file
      config_dir = "/tmp/openclaw-configs"
      FileUtils.mkdir_p(config_dir)
      config_path = "#{config_dir}/#{container_name}.json"
      File.write(config_path, config_json)

      env_args = build_environment.map { |k, v| "-e #{Shellwords.escape("#{k}=#{v}")}" }.join(" ")

      # Remove existing container if any
      system("docker rm -f #{container_name} 2>/dev/null")

      cmd = [
        "docker run -d",
        "--name #{container_name}",
        "--restart unless-stopped",
        "-p #{port}:18789",
        "-v #{container_name}-data:/home/node/.openclaw",
        "--memory #{container_memory_limit}",
        "--memory-swap #{container_memory_swap}",
        env_args,
        OpenSass.config.openclaw_image,
        "sh -c 'cp /tmp/openclaw-config.json /home/node/.openclaw/openclaw.json 2>/dev/null; node openclaw.mjs gateway --bind lan --port 18789 --allow-unconfigured'"
      ].join(" ")

      result = `#{cmd} 2>&1`.strip
      raise "Docker run failed: #{result}" unless $?.success?

      # Copy config into the volume and fix ownership
      system("docker cp #{config_path} #{container_name}:/tmp/openclaw-config.json 2>/dev/null")
      system("docker exec -u root #{container_name} sh -c 'chown -R node:node /home/node/.openclaw && cp /tmp/openclaw-config.json /home/node/.openclaw/openclaw.json && chown node:node /home/node/.openclaw/openclaw.json' 2>/dev/null")
      # Restart so it picks up the config
      system("docker restart #{container_name} 2>/dev/null")
      sleep 3

      # Verify it's running
      verify = `docker ps -q --filter name=#{container_name} 2>&1`.strip
      raise "Container not running after start" if verify.empty?

      result[0..11] # short container ID
    end

    def ensure_image_exists
      return if system("docker image inspect #{OpenSass.config.openclaw_image} > /dev/null 2>&1")
      system("docker pull #{OpenSass.config.openclaw_image}")
    end

    def create_container_record(container_id, port)
      Container.create!(
        project: @project,
        docker_id: container_id,
        host_port: port,
        status: "created"
      )
    end

    def build_environment
      {
        "OPENCLAW_GATEWAY_TOKEN" => @project.gateway_token,
        "OPENCLAW_GATEWAY_CONTROLUI_ALLOWINSECUREAUTH" => "true",
        "PROJECT_ID" => @project.id.to_s,
        "TENANT_ID" => @project.tenant_id.to_s,
        "NODE_OPTIONS" => "--max-old-space-size=#{@project.server_plan == 'pro' ? 3072 : 1280}",
        "PORT" => "3000"
      }
    end

    def build_config_json
      Containers::ConfigBuilder.call(project: @project, user: @user)
    end

    # Container memory limits per plan:
    # Standard: 1.5GB (2 fit on 4GB server with 512MB OS overhead)
    # Pro: 3.5GB (dedicated 4GB server, 512MB OS overhead)
    def container_memory_limit
      @project.server_plan == "pro" ? "3584m" : "1536m"
    end

    def container_memory_swap
      # Allow 2x memory for swap
      @project.server_plan == "pro" ? "7168m" : "3072m"
    end
  end
end
