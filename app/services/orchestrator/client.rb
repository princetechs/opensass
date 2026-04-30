# frozen_string_literal: true

module Orchestrator
  class Client
    class Error < StandardError; end

    def initialize(base_url: OpenSass.config.orchestrator_api_url,
                   token: OpenSass.config.orchestrator_api_token,
                   enabled: OpenSass.config.orchestrator_enabled)
      @base_url = base_url&.chomp("/")
      @token = token
      @enabled = enabled
    end

    def enabled?
      @enabled && @base_url.present? && @token.present?
    end

    def create_deployment(project:, user: nil)
      post("/v1/deployments", json: PayloadBuilder.new(project: project, user: user).create_deployment_payload)
    end

    def fetch_deployment(deployment_id)
      get("/v1/deployments/#{deployment_id}")
    end

    def start_deployment(deployment_id)
      post("/v1/deployments/#{deployment_id}/actions/start")
    end

    def stop_deployment(deployment_id)
      post("/v1/deployments/#{deployment_id}/actions/stop")
    end

    def restart_deployment(deployment_id)
      post("/v1/deployments/#{deployment_id}/actions/restart")
    end

    def reconfigure_deployment(deployment_id, project:, user: nil)
      post("/v1/deployments/#{deployment_id}/actions/reconfigure", json: PayloadBuilder.new(project: project, user: user).reconfigure_payload)
    end

    def destroy_deployment(deployment_id)
      delete("/v1/deployments/#{deployment_id}")
    end

    def fetch_logs(deployment_id, tail: 200)
      get("/v1/deployments/#{deployment_id}/logs", params: { tail: tail })
    end

    private

    def get(path, params: nil)
      request(:get, path, params: params)
    end

    def post(path, json: nil)
      request(:post, path, json: json)
    end

    def delete(path)
      request(:delete, path)
    end

    def request(method, path, params: nil, json: nil)
      raise Error, "Orchestrator client is not enabled" unless enabled?

      response = HTTP
        .headers(default_headers)
        .public_send(method, "#{@base_url}#{path}", params: params, json: json)

      parsed = response.body.to_s.presence && JSON.parse(response.body.to_s)

      return parsed if response.status.success?

      raise Error, "Orchestrator request failed (#{response.status}): #{parsed || response.body.to_s}"
    rescue JSON::ParserError => e
      raise Error, "Invalid orchestrator JSON response: #{e.message}"
    rescue HTTP::Error => e
      raise Error, "Orchestrator HTTP error: #{e.message}"
    end

    def default_headers
      {
        "Authorization" => "Bearer #{@token}",
        "Content-Type" => "application/json",
        "Accept" => "application/json",
        "X-Request-Id" => SecureRandom.uuid
      }
    end
  end
end
