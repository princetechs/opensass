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
      docker_container = create_docker_container(port)

      @result = create_container_record(docker_container.id, port)
      @project.reload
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

    def create_docker_container(port)
      ensure_image_exists
      setup_storage
      config_path = write_config_file

      Docker::Client.instance.create_container(
        name: container_name,
        image: OpenSass.config.openclaw_image,
        env: build_environment,
        ports: { "18789/tcp" => port },
        binds: [ "#{config_path}:/tmp/openclaw_config.json" ],
        memory: OpenSass.config.container_memory_limit,
        cpu: OpenSass.config.container_cpu_limit,
        command: [
          "sh", "-c",
          "mkdir -p /home/node/.openclaw && " \
          "cp /tmp/openclaw_config.json /home/node/.openclaw/openclaw.json && " \
          "node openclaw.mjs gateway --bind lan --port 18789 --allow-unconfigured"
        ]
      )
    end

    def ensure_image_exists
      client = Docker::Client.instance
      return if client.image_exists?(OpenSass.config.openclaw_image)

      client.pull_image(OpenSass.config.openclaw_image)
    end

    def create_container_record(docker_id, port)
      Container.create!(
        project: @project,
        docker_id: docker_id,
        host_port: port,
        status: "created"
      )
    end

    def container_name
      "openclaw-#{@project.tenant.subdomain}-#{@project.id}"
    end

    def build_environment
      env = {
        "OPENCLAW_GATEWAY_TOKEN" => @project.gateway_token,
        "OPENCLAW_GATEWAY_CONTROLUI_ALLOWINSECUREAUTH" => "true",
        "PROJECT_ID" => @project.id.to_s,
        "TENANT_ID" => @project.tenant_id.to_s,
        "NODE_OPTIONS" => "--max-old-space-size=1536",
        "PORT" => "3000"
      }



      env
    end





    def setup_storage
      FileUtils.mkdir_p(@project.storage_path)
      # Ensure secure permissions (only owner can read/write)
      FileUtils.chmod(0700, @project.storage_path)
    end

    def write_config_file
      config_json = Containers::ConfigBuilder.call(project: @project, user: @user)
      config_path = @project.storage_path.join("openclaw.json")

      File.write(config_path, config_json)
      FileUtils.chmod(0600, config_path)

      config_path
    end
  end
end
