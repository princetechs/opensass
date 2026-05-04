# frozen_string_literal: true

module Cloud
  class HetznerProvider < BaseProvider
    API_BASE = "https://api.hetzner.cloud/v1"

    def create_server(name:, size:, region:, ssh_public_key:)
      # First, create SSH key
      ssh_key_response = api_request(:post, "/ssh_keys", {
        name: "opensass-#{SecureRandom.hex(8)}",
        public_key: ssh_public_key
      })
      ssh_key_id = ssh_key_response.dig("ssh_key", "id")

      # Create server
      params = {
        name: name,
        server_type: size,
        location: region || cloud_provider.region,
        image: cloud_provider.config&.dig("image") || cloud_provider.ami_id || "ubuntu-24.04",
        ssh_keys: [ssh_key_id],
        labels: { "managed-by" => "opensass" }
      }

      response = api_request(:post, "/servers", params)
      server = response["server"]

      # Wait for server to get a public IP (usually instant with Hetzner)
      public_ip = server.dig("public_net", "ipv4", "ip")

      {
        instance_id: server["id"].to_s,
        public_ip: public_ip,
        ssh_key_id: ssh_key_id
      }
    end

    def destroy_server(instance_id)
      api_request(:delete, "/servers/#{instance_id}")
      true
    rescue StandardError => e
      Rails.logger.warn("[HetznerProvider] Destroy failed: #{e.message}")
      true
    end

    def server_status(instance_id)
      response = api_request(:get, "/servers/#{instance_id}")
      server = response["server"]

      {
        status: server["status"], # initializing, starting, running, stopping, off, deleting, migrating, rebuilding, unknown
        public_ip: server.dig("public_net", "ipv4", "ip")
      }
    rescue StandardError
      { status: "not_found", public_ip: nil }
    end

    def stop_server(instance_id)
      api_request(:post, "/servers/#{instance_id}/actions/shutdown")
      true
    end

    def start_server(instance_id)
      api_request(:post, "/servers/#{instance_id}/actions/poweron")
      true
    end

    private

    def api_request(method, path, body = nil)
      require "net/http"
      require "json"

      uri = URI("#{API_BASE}#{path}")
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = true

      request = case method
                when :get then Net::HTTP::Get.new(uri)
                when :post then Net::HTTP::Post.new(uri)
                when :delete then Net::HTTP::Delete.new(uri)
                when :put then Net::HTTP::Put.new(uri)
                end

      token = cloud_provider.parsed_credentials["api_token"]
      request["Authorization"] = "Bearer #{token}"
      request["Content-Type"] = "application/json"
      request.body = body.to_json if body

      response = http.request(request)

      unless response.is_a?(Net::HTTPSuccess) || response.is_a?(Net::HTTPNoContent)
        raise "Hetzner API error (#{response.code}): #{response.body}"
      end

      return {} if response.body.to_s.empty?
      JSON.parse(response.body)
    end
  end
end
