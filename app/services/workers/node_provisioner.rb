# frozen_string_literal: true

module Workers
  class NodeProvisioner
    CAPACITY_MAP = {
      "t3.small"        => { total_memory_mb: 2048, total_cpus: 2.0, max_containers: 1 },
      "c7i-flex.large"  => { total_memory_mb: 4096, total_cpus: 2.0, max_containers: 2 },
      "m7i-flex.large"  => { total_memory_mb: 7168, total_cpus: 1.5, max_containers: 3 },
      "CX22"            => { total_memory_mb: 3072, total_cpus: 2.0, max_containers: 2 },
      "CX32"            => { total_memory_mb: 7168, total_cpus: 3.0, max_containers: 3 },
      "cpx11"           => { total_memory_mb: 2048, total_cpus: 2.0, max_containers: 1 },
      "cpx21"           => { total_memory_mb: 4096, total_cpus: 3.0, max_containers: 2 },
      "cpx31"           => { total_memory_mb: 8192, total_cpus: 4.0, max_containers: 4 },
      "cax11"           => { total_memory_mb: 4096, total_cpus: 2.0, max_containers: 2 },
      "cax21"           => { total_memory_mb: 8192, total_cpus: 4.0, max_containers: 4 }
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

        # Install Docker and pull OpenClaw image via SSH
        install_docker_on_worker(
          public_ip: server_info[:public_ip],
          ssh_private_key: ssh_key[:private],
          ssh_user: @cloud_provider.ssh_user || "ec2-user"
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

    def install_docker_on_worker(public_ip:, ssh_private_key:, ssh_user:)
      require "net/ssh"

      Net::SSH.start(public_ip, ssh_user,
                     key_data: [ssh_private_key], timeout: 30, non_interactive: true,
                     verify_host_key: :never) do |ssh|
        commands = [
          "which docker > /dev/null 2>&1 && echo 'docker already installed' || (sudo yum install -y docker 2>/dev/null || sudo dnf install -y docker 2>/dev/null || (curl -fsSL https://get.docker.com | sh))",
          "sudo systemctl enable docker",
          "sudo systemctl start docker",
          "sudo docker image inspect #{OpenSass.config.openclaw_image} > /dev/null 2>&1 && echo 'image already present' || sudo docker pull #{OpenSass.config.openclaw_image}"
        ]
        commands.each do |cmd|
          result = ssh.exec!(cmd)
          Rails.logger.info("[NodeProvisioner] #{cmd.truncate(60)} => #{result.to_s.truncate(200)}")
        end
      end
    end

    def generate_ssh_keypair
      require "openssl"
      key = OpenSSL::PKey::RSA.new(4096)
      public_key = "#{key.ssh_type} #{[key.to_blob].pack('m0')}"
      { private: key.to_pem, public: public_key }
    end
  end
end
