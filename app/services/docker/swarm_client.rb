# frozen_string_literal: true

module Docker
  # Docker Swarm service management via CLI
  # Replaces standalone containers with distributed swarm services
  class SwarmClient
    class << self
      def instance
        @instance ||= new
      end

      def reset!
        @instance = nil
      end
    end

    # Create and start a swarm service
    def create_service(name:, image:, env: {}, port:, config_json:, memory: "2g", cpu: 1.0, command: nil)
      # Create a docker config for the openclaw.json
      config_name = "#{name}-config-#{SecureRandom.hex(4)}"
      create_docker_config(config_name, config_json)

      env_args = env.map { |k, v| "--env #{Shellwords.escape("#{k}=#{v}")}" }.join(" ")

      cmd = [
        "docker service create",
        "--name #{Shellwords.escape(name)}",
        "--replicas 1",
        "--publish published=#{port},target=18789,mode=ingress",
        "--limit-memory #{memory}",
        "--reserve-memory 256m",
        "--limit-cpu #{cpu}",
        "--config source=#{config_name},target=/tmp/openclaw_config.json,uid=1000,gid=1000,mode=0400",
        "--restart-condition on-failure",
        "--restart-delay 5s",
        "--restart-max-attempts 10",
        "--restart-window 300s",
        "--constraint 'node.labels.role==worker'",
        "--update-parallelism 1",
        "--update-delay 10s",
        "--log-driver json-file",
        "--log-opt max-size=10m",
        "--log-opt max-file=3",
        env_args,
        Shellwords.escape(image)
      ]

      if command
        cmd << command.map { |c| Shellwords.escape(c) }.join(" ")
      end

      result = run_cmd(cmd.join(" "))
      raise DockerError, "Failed to create service: #{result[:error]}" unless result[:success]

      service_id = result[:output].strip
      Rails.logger.info("[SwarmClient] Created service #{name} (#{service_id})")

      { service_id: service_id, config_name: config_name }
    end

    def start_service(name)
      # Scale replicas to 1
      update_replicas(name, 1)
    end

    def stop_service(name)
      # Scale replicas to 0
      update_replicas(name, 0)
    end

    def remove_service(name)
      # Get config names before removing service
      configs = service_configs(name)

      result = run_cmd("docker service rm #{Shellwords.escape(name)}")
      Rails.logger.info("[SwarmClient] Removed service #{name}")

      # Clean up associated docker configs
      configs.each do |cfg|
        run_cmd("docker config rm #{Shellwords.escape(cfg)}")
        Rails.logger.info("[SwarmClient] Removed config #{cfg}")
      end

      result[:success]
    end

    def service_status(name)
      result = run_cmd("docker service inspect #{Shellwords.escape(name)} --format '{{.Spec.Mode.Replicated.Replicas}} {{json .UpdateStatus}}'")
      return { status: "not_found", running: false } unless result[:success]

      # Check if tasks are running
      tasks = run_cmd("docker service ps #{Shellwords.escape(name)} --filter 'desired-state=running' --format '{{.CurrentState}}'")
      running = tasks[:output].to_s.include?("Running")

      { status: running ? "running" : "stopped", running: running }
    end

    def service_logs(name, tail: 100)
      result = run_cmd("docker service logs #{Shellwords.escape(name)} --tail #{tail} 2>&1")
      result[:output] || ""
    end

    def service_exists?(name)
      result = run_cmd("docker service inspect #{Shellwords.escape(name)} --format '{{.ID}}' 2>/dev/null")
      result[:success] && result[:output].to_s.strip.present?
    end

    def update_service_config(name, config_json:)
      # Create new config
      config_name = "#{name}-config-#{SecureRandom.hex(4)}"
      create_docker_config(config_name, config_json)

      # Get old config name
      old_configs = service_configs(name)

      # Update service with new config
      rm_args = old_configs.map { |c| "--config-rm #{c}" }.join(" ")
      add_arg = "--config-add source=#{config_name},target=/tmp/openclaw_config.json,uid=1000,gid=1000,mode=0400"

      result = run_cmd("docker service update #{rm_args} #{add_arg} #{Shellwords.escape(name)}")
      raise DockerError, "Failed to update service config: #{result[:error]}" unless result[:success]

      # Remove old configs
      old_configs.each { |c| run_cmd("docker config rm #{c}") }

      config_name
    end

    # Image operations (still use Docker API)
    def image_exists?(image_name)
      ::Docker::Image.get(image_name)
      true
    rescue ::Docker::Error::NotFoundError
      false
    end

    def pull_image(image_name)
      result = run_cmd("docker pull #{Shellwords.escape(image_name)}")
      raise DockerError, "Failed to pull image: #{result[:error]}" unless result[:success]
      true
    end

    def healthy?
      result = run_cmd("docker info --format '{{.Swarm.LocalNodeState}}'")
      result[:success] && result[:output].to_s.strip == "active"
    end

    private

    def update_replicas(name, count)
      result = run_cmd("docker service scale #{Shellwords.escape(name)}=#{count}")
      raise DockerError, "Failed to scale service: #{result[:error]}" unless result[:success]
      Rails.logger.info("[SwarmClient] Scaled #{name} to #{count} replicas")
      true
    end

    def create_docker_config(name, content)
      # Write config to temp file and create docker config
      Tempfile.create(["docker-config", ".json"]) do |f|
        f.write(content)
        f.flush
        result = run_cmd("docker config create #{Shellwords.escape(name)} #{f.path}")
        raise DockerError, "Failed to create docker config: #{result[:error]}" unless result[:success]
      end
    end

    def service_configs(name)
      result = run_cmd("docker service inspect #{Shellwords.escape(name)} --format '{{range .Spec.TaskTemplate.ContainerSpec.Configs}}{{.ConfigName}} {{end}}' 2>/dev/null")
      return [] unless result[:success]
      result[:output].to_s.strip.split
    end

    def run_cmd(cmd)
      Rails.logger.debug("[SwarmClient] Running: #{cmd}")
      output = `#{cmd} 2>&1`
      { success: $?.success?, output: output, error: $?.success? ? nil : output }
    end
  end
end
