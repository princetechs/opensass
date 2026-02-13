# frozen_string_literal: true

module Workers
  class Provisioner < BaseService
    def initialize(project:, user: nil, cloud_provider: nil, size: nil)
      super()
      @project = project
      @user = user
      @cloud_provider = cloud_provider
      @size = size
    end

    private

    def perform
      validate!
      @project.provision! if @project.pending?

      # Generate SSH keypair
      ssh_key = generate_ssh_keypair
      provider = resolve_provider
      cloud = Cloud::ProviderFactory.for(provider)

      # Create worker record
      worker = create_worker_record(provider, ssh_key[:private])

      begin
        # Create cloud server
        server_name = "opensass-#{@project.tenant.subdomain}-#{@project.id}"
        server_info = cloud.create_server(
          name: server_name,
          size: worker.size,
          region: worker.region,
          ssh_public_key: ssh_key[:public]
        )

        worker.update!(
          instance_id: server_info[:instance_id],
          public_ip: server_info[:public_ip]
        )

        # Wait for server to be SSH-ready
        Rails.logger.info("[Workers::Provisioner] Waiting for server #{server_info[:public_ip]} to be ready...")
        unless cloud.wait_for_ready(server_info[:public_ip], timeout: 300)
          raise "Server did not become SSH-ready within timeout"
        end

        # Build config and setup container
        config_json = Containers::ConfigBuilder.call(project: @project, user: @user)
        env_vars = build_environment(worker)

        cloud.setup_container(
          public_ip: server_info[:public_ip],
          ssh_private_key: ssh_key[:private],
          config_json: config_json,
          env_vars: env_vars,
          worker: worker
        )

        worker.mark_running!
        @project.start! if @project.may_start?

        # Also create a container record for backward compatibility
        create_container_record(worker)

        # Update nginx to route to worker
        Containers::NginxUpdater.call

        @result = worker
      rescue StandardError => e
        worker.update!(error_message: e.message)
        worker.mark_error! if worker.may_mark_error?
        @project.fail! if @project.may_fail?
        raise
      end
    end

    def validate!
      add_error("Project already has a worker") if @project.worker.present?
      add_error("Project must be pending") unless @project.pending? || @project.provisioning?
      raise ActiveRecord::Rollback if errors.any?
    end

    def resolve_provider
      @cloud_provider || @project.tenant.cloud_providers.active.first ||
        CloudProvider.where(tenant_id: nil).active.first ||
        raise("No active cloud provider configured")
    end

    def generate_ssh_keypair
      require "openssl"
      key = OpenSSL::PKey::RSA.new(4096)
      public_key = "#{key.ssh_type} #{[key.to_blob].pack('m0')}"
      { private: key.to_pem, public: public_key }
    end

    def create_worker_record(provider, ssh_private_key)
      size = @size || provider.try(:default_size).presence || size_for_plan(provider.provider_type)
      region = provider.region

      Worker.create!(
        project: @project,
        cloud_provider: provider,
        size: size,
        region: region,
        ssh_key: ssh_private_key,
        status: "provisioning"
      )
    end

    def size_for_plan(provider_type)
      plan = @project.try(:server_plan) || "standard"
      case provider_type
      when "aws"
        case plan
        when "pro" then "c7i-flex.large"
        else "t3.small"
        end
      when "hetzner"
        case plan
        when "pro" then "CX32"
        else "CX22"
        end
      else
        "t3.small"
      end
    end

    def build_environment(worker)
      {
        "OPENCLAW_GATEWAY_TOKEN" => @project.gateway_token,
        "OPENCLAW_GATEWAY_CONTROLUI_ALLOWINSECUREAUTH" => "true",
        "PROJECT_ID" => @project.id.to_s,
        "TENANT_ID" => @project.tenant_id.to_s,
        "NODE_OPTIONS" => "--max-old-space-size=#{worker.node_heap_size_mb}",
        "PORT" => "3000"
      }
    end

    def create_container_record(worker)
      # Create a Container record for backward compatibility with existing UI/logic
      Container.create!(
        project: @project,
        docker_id: "worker-#{worker.id}",
        host_port: 18789,
        status: "running",
        started_at: Time.current
      )
    end
  end
end
