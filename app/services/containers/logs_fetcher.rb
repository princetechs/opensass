# frozen_string_literal: true

module Containers
  class LogsFetcher < BaseService
    def initialize(container:)
      super()
      @container = container
    end

    private

    def perform
      validate_container!
      @result = fetch_container_logs
    end

    def validate_container!
      add_error("Container not found") unless @container
      add_error("Container has no Docker ID") unless @container&.docker_id
      raise ActiveRecord::Rollback if errors.any?
    end

    def fetch_container_logs
      worker = @container.worker_node
      
      if worker&.local? || worker.nil?
        fetch_local_logs
      else
        fetch_remote_logs(worker)
      end
    rescue StandardError => e
      add_error("Failed to fetch logs: #{e.message}")
      "Error: Could not retrieve container logs"
    end

    def fetch_local_logs
      docker_client = Docker::Client.instance
      logs = docker_client.logs(@container.docker_id, tail: 100)
      clean_log_output(logs)
    end

    def fetch_remote_logs(worker)
      result = nil
      
      Net::SSH.start(worker.public_ip, worker.ssh_user, 
                     key_data: [worker.ssh_private_key], 
                     timeout: 10,
                     non_interactive: true,
                     verify_host_key: :never) do |ssh|
        
        # Use docker API through remote SSH instead of direct shell command
        result = ssh.exec!("sudo docker logs --tail 100 #{@container.docker_id} 2>&1")
      end
      
      clean_log_output(result)
    rescue Net::SSH::Exception => e
      add_error("SSH connection failed: #{e.message}")
      "Error: Could not connect to container host"
    rescue StandardError => e
      add_error("Remote log fetch failed: #{e.message}")
      "Error: Could not retrieve remote container logs"
    end

    def clean_log_output(logs)
      return "" unless logs
      
      # Clean and sanitize log output
      logs.to_s.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
           .lines
           .last(100) # Limit to last 100 lines
           .join
    end
  end
end