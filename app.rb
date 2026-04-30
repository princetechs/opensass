# frozen_string_literal: true

require "json"
require "sinatra/base"
require_relative "./lib/deployment_store"
require_relative "./lib/request_auth"
require_relative "./lib/deployment_manager"

module StackOrchestrator
  class App < Sinatra::Base
    configure do
      set :show_exceptions, false
      set :store, DeploymentStore.new
      set :manager, DeploymentManager.new(store: settings.store)
    end

    before do
      content_type :json
      halt 401, json(error: "unauthorized") unless public_route? || RequestAuth.authorized?(env)
    end

    get "/up" do
      json ok: true, service: "stack-orchestrator"
    end

    post "/v1/deployments" do
      payload = parse_json_body
      deployment = settings.manager.create(payload)

      status 202
      json deployment.slice("deploymentId", "externalRef", "stackSlug", "status", "endpoints", "runtimeMetadata")
    end

    get "/v1/deployments/:id" do
      deployment = settings.manager.fetch(params[:id])
      halt 404, json(error: "not_found") unless deployment

      json deployment
    end

    post "/v1/deployments/:id/actions/start" do
      deployment = settings.manager.start(params[:id])
      status 202
      json deployment.slice("deploymentId", "status", "updatedAt", "runtimeMetadata", "endpoints")
    end

    post "/v1/deployments/:id/actions/stop" do
      deployment = settings.manager.stop(params[:id])
      status 202
      json deployment.slice("deploymentId", "status", "updatedAt", "runtimeMetadata", "endpoints")
    end

    post "/v1/deployments/:id/actions/restart" do
      deployment = settings.manager.restart(params[:id])
      status 202
      json deployment.slice("deploymentId", "status", "updatedAt", "runtimeMetadata", "endpoints")
    end

    post "/v1/deployments/:id/actions/reconfigure" do
      deployment = settings.manager.reconfigure(params[:id], parse_json_body)
      status 202
      json deployment.slice("deploymentId", "status", "updatedAt", "runtimeMetadata", "endpoints")
    end

    get "/v1/deployments/:id/logs" do
      logs = settings.manager.logs(params[:id], tail: params.fetch("tail", 200).to_i)
      json deploymentId: params[:id], logs: logs.fetch("logs")
    end

    delete "/v1/deployments/:id" do
      deployment = settings.manager.destroy(params[:id])
      halt 404, json(error: "not_found") unless deployment

      status 202
      json deployment.slice("deploymentId", "status", "updatedAt")
    end

    error JSON::ParserError do
      status 400
      json error: "invalid_json"
    end

    error do
      error = env["sinatra.error"]
      status error&.message == "Deployment not found" ? 404 : 500
      json error: error&.message || "unknown_error"
    end

    private

    def public_route?
      request.path_info == "/up"
    end

    def parse_json_body
      body = request.body.read
      return {} if body.nil? || body.strip.empty?

      JSON.parse(body)
    ensure
      request.body.rewind
    end

    def json(payload)
      JSON.pretty_generate(payload)
    end
  end
end
