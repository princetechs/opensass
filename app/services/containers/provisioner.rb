# frozen_string_literal: true

module Containers
  class Provisioner < BaseService
    def initialize(project:, user: nil)
      super()
      @project = project
      @user = user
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
      Containers::NginxUpdater.call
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
        "-v #{config_path}:/home/node/.openclaw/openclaw.json:ro",
        "-v #{container_name}-data:/home/node/.openclaw/workspace",
        "--memory #{OpenSass.config.container_memory_limit}",
        "--memory-swap #{memory_swap}",
        env_args,
        OpenSass.config.openclaw_image,
        "node openclaw.mjs gateway --bind lan --port 18789 --allow-unconfigured"
      ].join(" ")

      result = `#{cmd} 2>&1`.strip
      raise "Docker run failed: #{result}" unless $?.success?

      # Fix workspace ownership (volume created as root, openclaw runs as node)
      system("docker exec -u root #{container_name} chown -R node:node /home/node/.openclaw/workspace 2>/dev/null")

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
        "NODE_OPTIONS" => "--max-old-space-size=1536",
        "PORT" => "3000"
      }
    end

    def build_config_json
      Containers::ConfigBuilder.call(project: @project, user: @user)
    end

    def memory_swap
      mem = OpenSass.config.container_memory_limit
      val = mem.to_i
      "#{val * 2}g"
    end
  end
end
