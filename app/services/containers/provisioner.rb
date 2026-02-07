# frozen_string_literal: true

module Containers
  class Provisioner < BaseService
    # Map our provider names to OpenClaw environment variable names
    API_KEY_ENV_MAPPING = {
      "anthropic" => "ANTHROPIC_API_KEY",
      "openai" => "OPENAI_API_KEY",
      "google" => "GEMINI_API_KEY",
      "azure" => "AZURE_OPENAI_API_KEY",
      "bedrock" => "AWS_ACCESS_KEY_ID",  # Bedrock uses AWS creds
      "ollama" => nil  # No API key needed for local Ollama
    }.freeze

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

      # Build the config JSON with proper escaping
      config_json = build_openclaw_config_json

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
          "cat > /home/node/.openclaw/openclaw.json << 'EOFCONFIG'\n#{config_json}\nEOFCONFIG\n" \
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
        "NODE_OPTIONS" => "--max-old-space-size=2560",
        "PORT" => "3000"
      }

      # Add API keys as environment variables for fallback
      @project.llm_configs.enabled.each do |config|
        env_var_name = API_KEY_ENV_MAPPING[config.provider]
        env[env_var_name] = config.api_key if env_var_name && config.has_api_key?
      end

      env
    end

    # Build the complete OpenClaw config JSON
    def build_openclaw_config_json
      config = {
        gateway: {
          mode: OpenSass.config.gateway_mode,
          auth: {
            token: @project.gateway_token
          },
          controlUi: {
            allowInsecureAuth: true
          }
        },
        env: build_api_keys_for_config
      }

      # Convert to pretty JSON for readability in file
      JSON.pretty_generate(config)
    end

    # Build API keys hash for the env section of OpenClaw config
    def build_api_keys_for_config
      resolver = ApiKeyResolver.new(user: @user, project: @project)
      api_keys = {}

      UserApiKey::PROVIDERS.each do |provider|
        key = resolver.resolve(provider)
        next unless key

        env_var_name = API_KEY_ENV_MAPPING[provider]
        api_keys[env_var_name] = key if env_var_name
      end

      api_keys
    end
  end
end
