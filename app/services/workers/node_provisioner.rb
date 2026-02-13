# frozen_string_literal: true

module Workers
  class NodeProvisioner
    CAPACITY_MAP = {
      "t3.small"        => { total_memory_mb: 2048, total_cpus: 2.0, max_containers: 1 },
      "c7i-flex.large"  => { total_memory_mb: 3072, total_cpus: 1.5, max_containers: 2 },
      "m7i-flex.large"  => { total_memory_mb: 7168, total_cpus: 1.5, max_containers: 3 },
      "CX22"            => { total_memory_mb: 3072, total_cpus: 2.0, max_containers: 2 },
      "CX32"            => { total_memory_mb: 7168, total_cpus: 3.0, max_containers: 3 }
    }.freeze

    def self.call(cloud_provider:, instance_type:)
      new(cloud_provider: cloud_provider, instance_type: instance_type).call
    end

    def initialize(cloud_provider:, instance_type:)
      @cloud_provider = cloud_provider
      @instance_type = instance_type
    end

    def call
      ssh_key = generate_ssh_keypair
      cloud = Cloud::ProviderFactory.for(@cloud_provider)

      capacity = CAPACITY_MAP[@instance_type] || CAPACITY_MAP["c7i-flex.large"]

      worker_node = WorkerNode.create!(
        cloud_provider: @cloud_provider,
        instance_type: @instance_type,
        region: @cloud_provider.region,
        status: "provisioning",
        ssh_private_key: ssh_key[:private],
        ssh_user: @cloud_provider.ssh_user,
        total_memory_mb: capacity[:total_memory_mb],
        total_cpus: capacity[:total_cpus],
        max_containers: capacity[:max_containers],
        launched_at: Time.current
      )

      begin
        server_name = "opensass-worker-#{worker_node.id}"
        server_info = cloud.create_server(
          name: server_name,
          size: @instance_type,
          region: @cloud_provider.region,
          ssh_public_key: ssh_key[:public]
        )

        worker_node.update!(
          instance_id: server_info[:instance_id],
          public_ip: server_info[:public_ip],
          private_ip: server_info[:private_ip]
        )

        # Wait for SSH ready
        unless cloud.wait_for_ready(server_info[:public_ip], timeout: 300)
          raise "Server did not become SSH-ready within timeout"
        end

        # Install Docker and pull image
        cloud.install_docker(
          public_ip: server_info[:public_ip],
          ssh_private_key: ssh_key[:private],
          ssh_user: @cloud_provider.ssh_user
        )

        worker_node.mark_ready!
        worker_node
      rescue StandardError => e
        worker_node.update!(error_message: e.message)
        worker_node.mark_error! if worker_node.may_mark_error?
        raise
      end
    end

    private

    def generate_ssh_keypair
      require "openssl"
      key = OpenSSL::PKey::RSA.new(4096)
      public_key = "#{key.ssh_type} #{[key.to_blob].pack('m0')}"
      { private: key.to_pem, public: public_key }
    end
  end
end
