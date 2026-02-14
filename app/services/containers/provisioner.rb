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
      service_result = create_swarm_service(port, config_json)

      @result = create_container_record(service_result[:service_id], port, service_result[:config_name])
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

    def create_swarm_service(port, config_json)
      ensure_image_exists

      Docker::SwarmClient.instance.create_service(
        name: service_name,
        image: OpenSass.config.openclaw_image,
        env: build_environment,
        port: port,
        config_json: config_json,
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
      client = Docker::SwarmClient.instance
      return if client.image_exists?(OpenSass.config.openclaw_image)

      client.pull_image(OpenSass.config.openclaw_image)
    end

    def create_container_record(service_id, port, config_name = nil)
      Container.create!(
        project: @project,
        docker_id: service_id,
        host_port: port,
        status: "created"
      )
    end

    def service_name
      "openclaw-#{@project.tenant.subdomain}-#{@project.id}"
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
  end
end
