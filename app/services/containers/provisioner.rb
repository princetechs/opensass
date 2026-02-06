# frozen_string_literal: true

module Containers
  class Provisioner < BaseService
    def initialize(project:)
      super()
      @project = project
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

      Docker::Client.instance.create_container(
        name: container_name,
        image: OpenSass.config.openclaw_image,
        env: build_environment,
        ports: { "18789/tcp" => port },
        memory: OpenSass.config.container_memory_limit,
        cpu: OpenSass.config.container_cpu_limit,
        command: [
          "sh", "-c",
          "mkdir -p /home/node/.openclaw && " \
          "echo '{\"gateway\":{\"mode\":\"#{OpenSass.config.gateway_mode}\",\"auth\":{\"token\":\"'\"$OPENCLAW_GATEWAY_TOKEN\"'\"},\"controlUi\":{\"allowInsecureAuth\":true}}}' > /home/node/.openclaw/openclaw.json && " \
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
      config = @project.llm_configs.primary.first || @project.llm_configs.enabled.first

      env = {
        "OPENCLAW_GATEWAY_TOKEN" => @project.gateway_token,
        "OPENCLAW_GATEWAY_CONTROLUI_ALLOWINSECUREAUTH" => "true",
        "PROJECT_ID" => @project.id.to_s,
        "TENANT_ID" => @project.tenant_id.to_s,
        "NODE_OPTIONS" => "--max-old-space-size=2560",
        "PORT" => "3000"
      }

      if config
        env["LLM_PROVIDER"] = config.provider
        env["LLM_MODEL"] = config.llm_model
        env["LLM_API_KEY"] = config.api_key if config.has_api_key?
      end

      env
    end
  end
end
