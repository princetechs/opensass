# frozen_string_literal: true

require "json"
require "sinatra/base"

module StackOrchestrator
  class App < Sinatra::Base
    configure do
      set :show_exceptions, false
    end

    before do
      content_type :json
    end

    get "/up" do
      json ok: true, service: "stack-orchestrator"
    end

    post "/v1/deployments" do
      payload = parse_json_body

      status 202
      json(
        deploymentId: "stub-#{Time.now.to_i}",
        status: "accepted",
        received: payload.slice("externalRef", "stack", "plan", "placement")
      )
    end

    get "/v1/deployments/:id" do
      json(
        deploymentId: params[:id],
        status: "stub",
        message: "Implementation pending"
      )
    end

    post "/v1/deployments/:id/actions/start" do
      status 202
      json deploymentId: params[:id], action: "start", status: "accepted"
    end

    post "/v1/deployments/:id/actions/stop" do
      status 202
      json deploymentId: params[:id], action: "stop", status: "accepted"
    end

    post "/v1/deployments/:id/actions/restart" do
      status 202
      json deploymentId: params[:id], action: "restart", status: "accepted"
    end

    post "/v1/deployments/:id/actions/reconfigure" do
      status 202
      json deploymentId: params[:id], action: "reconfigure", status: "accepted", received: parse_json_body
    end

    get "/v1/deployments/:id/logs" do
      json deploymentId: params[:id], logs: ""
    end

    delete "/v1/deployments/:id" do
      status 202
      json deploymentId: params[:id], action: "destroy", status: "accepted"
    end

    error JSON::ParserError do
      status 400
      json error: "invalid_json"
    end

    error do
      status 500
      json error: env["sinatra.error"]&.message || "unknown_error"
    end

    private

    def parse_json_body
      body = request.body.read
      return {} if body.nil? || body.strip.empty?

      JSON.parse(body)
    end

    def json(payload)
      JSON.pretty_generate(payload)
    end
  end
end
