# frozen_string_literal: true

module Containers
  class PairingManager
    def initialize(container)
      @container = container
      @worker_node = container.worker_node
      @container_name = container.container_docker_name
    end

    def list_pending
      pairing_data = read_file("telegram-pairing.json")
      return [] unless pairing_data

      parsed = JSON.parse(pairing_data)
      # OpenClaw uses "requests" key (not "pending")
      requests = parsed.dig("requests") || parsed.dig("pending") || []
      
      # Normalize field names for the view
      requests.map do |r|
        {
          "senderId" => r["id"] || r["senderId"],
          "displayName" => [r.dig("meta", "firstName"), r.dig("meta", "username")].compact.first || r["displayName"],
          "username" => r.dig("meta", "username"),
          "timestamp" => r["createdAt"] || r["timestamp"],
          "code" => r["code"]
        }
      end
    rescue JSON::ParserError, StandardError => e
      Rails.logger.error("Failed to parse pending pairings: #{e.message}")
      []
    end

    def list_approved
      allowfrom_data = read_file("telegram-allowFrom.json")
      return [] unless allowfrom_data

      parsed = JSON.parse(allowfrom_data)
      allow_list = parsed.dig("allowFrom") || []
      
      # Filter out wildcard entries for display
      allow_list.reject { |sender| sender == "*" }
    rescue JSON::ParserError, StandardError => e
      Rails.logger.error("Failed to parse approved pairings: #{e.message}")
      []
    end

    def approve(sender_id)
      # Add to allowFrom list
      allowfrom_data = read_file("telegram-allowFrom.json") || '{"version":1,"allowFrom":[]}'
      parsed = JSON.parse(allowfrom_data)
      
      allow_list = parsed["allowFrom"] || []
      unless allow_list.include?(sender_id)
        allow_list << sender_id
        parsed["allowFrom"] = allow_list
        write_file("telegram-allowFrom.json", parsed.to_json)
      end

      # Remove from pending list
      remove_from_pending(sender_id)
      
      true
    rescue StandardError => e
      Rails.logger.error("Failed to approve pairing for #{sender_id}: #{e.message}")
      false
    end

    def revoke(sender_id)
      allowfrom_data = read_file("telegram-allowFrom.json")
      return false unless allowfrom_data

      parsed = JSON.parse(allowfrom_data)
      allow_list = parsed["allowFrom"] || []
      
      if allow_list.include?(sender_id)
        allow_list.delete(sender_id)
        parsed["allowFrom"] = allow_list
        write_file("telegram-allowFrom.json", parsed.to_json)
      end
      
      true
    rescue JSON::ParserError, StandardError => e
      Rails.logger.error("Failed to revoke pairing for #{sender_id}: #{e.message}")
      false
    end

    private

    attr_reader :container, :worker_node, :container_name

    def remove_from_pending(sender_id)
      pairing_data = read_file("telegram-pairing.json")
      return unless pairing_data

      parsed = JSON.parse(pairing_data)
      # OpenClaw uses "requests" key with "id" field
      requests = parsed["requests"] || parsed["pending"] || []
      
      requests.reject! { |entry| (entry["id"] || entry["senderId"]) == sender_id }
      parsed["requests"] = requests
      parsed.delete("pending")
      
      write_file("telegram-pairing.json", parsed.to_json)
    rescue JSON::ParserError, StandardError => e
      Rails.logger.error("Failed to remove from pending list: #{e.message}")
    end

    def read_file(filename)
      if worker_node.local?
        read_file_local(filename)
      else
        read_file_remote(filename)
      end
    end

    def write_file(filename, content)
      if worker_node.local?
        write_file_local(filename, content)
      else
        write_file_remote(filename, content)
      end
    end

    def read_file_local(filename)
      result = `docker exec #{container_name} cat /home/node/.openclaw/credentials/#{filename} 2>/dev/null`.strip
      result.empty? ? nil : result
    rescue StandardError => e
      Rails.logger.error("Failed to read #{filename} locally: #{e.message}")
      nil
    end

    def write_file_local(filename, content)
      # Use piped tee to avoid shell escaping issues with nested quotes
      system("docker exec -u root #{container_name} mkdir -p /home/node/.openclaw/credentials")
      IO.popen(["docker", "exec", "-i", "-u", "root", container_name, "tee", "/home/node/.openclaw/credentials/#{filename}"], "w") do |io|
        io.write(content)
      end
      system("docker exec -u root #{container_name} chown -R node:node /home/node/.openclaw/credentials")
    rescue StandardError => e
      Rails.logger.error("Failed to write #{filename} locally: #{e.message}")
      false
    end

    def read_file_remote(filename)
      require "net/ssh"
      
      Net::SSH.start(worker_node.public_ip, worker_node.ssh_user,
        key_data: [worker_node.ssh_private_key], timeout: 30, verify_host_key: :never) do |ssh|
        
        result = ssh.exec!("sudo docker exec #{container_name} cat /home/node/.openclaw/credentials/#{filename} 2>/dev/null")
        result&.strip&.empty? ? nil : result&.strip
      end
    rescue StandardError => e
      Rails.logger.error("Failed to read #{filename} remotely: #{e.message}")
      nil
    end

    def write_file_remote(filename, content)
      require "net/ssh"
      
      Net::SSH.start(worker_node.public_ip, worker_node.ssh_user,
        key_data: [worker_node.ssh_private_key], timeout: 30, verify_host_key: :never) do |ssh|
        
        # Use piped tee to avoid shell escaping issues
        ssh.exec!("sudo docker exec -u root #{container_name} mkdir -p /home/node/.openclaw/credentials")
        ssh.exec!("echo '#{content.gsub("'", "'\\''")}' | sudo docker exec -i -u root #{container_name} tee /home/node/.openclaw/credentials/#{filename} > /dev/null")
        ssh.exec!("sudo docker exec -u root #{container_name} chown -R node:node /home/node/.openclaw/credentials")
      end
      true
    rescue StandardError => e
      Rails.logger.error("Failed to write #{filename} remotely: #{e.message}")
      false
    end
  end
end