# frozen_string_literal: true

require "securerandom"
require_relative "./base_provider"

module StackOrchestrator
  module Cloud
    class HetznerProvider < BaseProvider
      API_BASE = "https://api.hetzner.cloud/v1"

      def create_server(name:, size:, region:, ssh_public_key:)
        key = json_request(:post, "#{API_BASE}/ssh_keys",
          headers: auth_headers,
          body: { name: "stack-orchestrator-#{SecureRandom.hex(6)}", public_key: ssh_public_key })

        response = json_request(:post, "#{API_BASE}/servers",
          headers: auth_headers,
          body: {
            name: name,
            server_type: size,
            location: region || config.fetch("region"),
            image: config["image"] || "ubuntu-24.04",
            ssh_keys: [key.dig("ssh_key", "id")],
            labels: { "managed-by" => "stack-orchestrator" }
          })

        server = response.fetch("server")
        {
          instance_id: server.fetch("id").to_s,
          public_ip: server.dig("public_net", "ipv4", "ip"),
          private_ip: nil,
          metadata: { "sshKeyId" => key.dig("ssh_key", "id") }
        }
      end

      def destroy_server(instance_id)
        json_request(:delete, "#{API_BASE}/servers/#{instance_id}", headers: auth_headers)
        true
      rescue StandardError
        true
      end

      def server_status(instance_id)
        response = json_request(:get, "#{API_BASE}/servers/#{instance_id}", headers: auth_headers)
        server = response.fetch("server")
        { status: server["status"], public_ip: server.dig("public_net", "ipv4", "ip") }
      end

      private

      def auth_headers
        {
          "Authorization" => "Bearer #{config.fetch("api_token")}",
          "Content-Type" => "application/json"
        }
      end
    end
  end
end
