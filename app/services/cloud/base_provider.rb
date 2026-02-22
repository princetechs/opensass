# frozen_string_literal: true

module Cloud
  class BaseProvider
    attr_reader :cloud_provider

    def initialize(cloud_provider)
      @cloud_provider = cloud_provider
      @credentials = cloud_provider.parsed_credentials
    end

    # Create a new server instance
    # Returns { instance_id:, public_ip: }
    def create_server(name:, size:, region:, ssh_public_key:)
      raise NotImplementedError, "#{self.class} must implement #create_server"
    end

    # Destroy/terminate a server
    def destroy_server(instance_id)
      raise NotImplementedError, "#{self.class} must implement #destroy_server"
    end

    # Get server status
    # Returns { status:, public_ip: }
    def server_status(instance_id)
      raise NotImplementedError, "#{self.class} must implement #server_status"
    end

    # Wait for server to be ready (SSH accessible)
    def wait_for_ready(public_ip, timeout: 300, ssh_private_key: nil)
      require "socket"
      deadline = Time.current + timeout

      while Time.current < deadline
        begin
          Socket.tcp(public_ip, 22, connect_timeout: 5) do |sock|
            sock.close
          end
          return true
        rescue Errno::ECONNREFUSED, Errno::ETIMEDOUT, Errno::EHOSTUNREACH,
               SocketError, IOError
          sleep 10
        end
      end

      false
    end

    # Setup container on the worker via SSH
    def setup_container(public_ip:, ssh_private_key:, config_json:, env_vars:, worker:)
      require "net/ssh"
      require "net/scp"

      Net::SSH.start(public_ip, cloud_provider.ssh_user,
                     key_data: [ssh_private_key], timeout: 30, non_interactive: true, verify_host_key: :never) do |ssh|
        # Install Docker (idempotent — skips if already present)
        install_docker(ssh)

        # Pull the OpenClaw image
        ssh.exec!("sudo docker pull #{OpenSass.config.openclaw_image}")

        # Write config file
        ssh.exec!("sudo mkdir -p /opt/openclaw")
        write_remote_file(ssh, "/opt/openclaw/openclaw.json", config_json)

        # Stop any existing container
        ssh.exec!("sudo docker rm -f openclaw 2>/dev/null || true")

        # Build docker run command
        docker_cmd = build_docker_run_cmd(env_vars, worker)
        result = ssh.exec!(docker_cmd)
        Rails.logger.info("[Cloud::BaseProvider] Container started: #{result}")
      end
    end

    # Check container health via SSH
    def check_container_health(public_ip:, ssh_private_key:)
      require "net/ssh"

      Net::SSH.start(public_ip, cloud_provider.ssh_user,
                     key_data: [ssh_private_key], timeout: 10, non_interactive: true, verify_host_key: :never) do |ssh|
        result = ssh.exec!("sudo docker ps --filter name=openclaw --format '{{.Status}}'")
        return result.to_s.include?("Up") ? "healthy" : "unhealthy"
      end
    rescue StandardError => e
      Rails.logger.error("[Cloud::BaseProvider] Health check failed: #{e.message}")
      "unknown"
    end

    # Stop container via SSH
    def stop_container(public_ip:, ssh_private_key:)
      require "net/ssh"

      Net::SSH.start(public_ip, cloud_provider.ssh_user,
                     key_data: [ssh_private_key], timeout: 10, non_interactive: true, verify_host_key: :never) do |ssh|
        ssh.exec!("sudo docker stop openclaw")
      end
    end

    protected

    def install_docker(ssh)
      commands = [
        "which docker > /dev/null 2>&1 && exit 0 || true",
        "sudo yum install -y docker 2>/dev/null || sudo dnf install -y docker 2>/dev/null || (curl -fsSL https://get.docker.com | sh)",
        "sudo systemctl enable docker",
        "sudo systemctl start docker"
      ]
      commands.each do |cmd|
        result = ssh.exec!(cmd)
        Rails.logger.info("[Cloud::BaseProvider] install_docker: #{cmd} => #{result}")
      end
    end

    def write_remote_file(ssh, path, content)
      # Use heredoc to write file contents
      escaped = content.gsub("'", "'\\''")
      ssh.exec!("cat > #{path} << 'OCEOF'\n#{content}\nOCEOF")
    end

    def build_docker_run_cmd(env_vars, worker)
      env_args = env_vars.map { |k, v| "-e #{Shellwords.escape("#{k}=#{v}")}" }.join(" ")

      [
        "sudo docker run -d",
        "--name openclaw",
        "--restart unless-stopped",
        "-p 18789:18789",
        "-v /opt/openclaw/openclaw.json:/home/node/.openclaw/openclaw.json:ro",
        "-v openclaw-data:/home/node/.openclaw/workspace",
        "--memory #{worker.container_memory_limit}",
        env_args,
        OpenSass.config.openclaw_image,
        "node openclaw.mjs gateway --bind lan --port 18789 --allow-unconfigured"
      ].join(" ")
    end
  end
end
