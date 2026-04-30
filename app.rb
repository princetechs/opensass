# frozen_string_literal: true

require "json"
require "sinatra/base"
require_relative "./lib/deployment_store"
require_relative "./lib/request_auth"

module StackOrchestrator
  class App < Sinatra::Base
    configure do
      set :show_exceptions, false
      set :store, DeploymentStore.new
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
      deployment = settings.store.create(payload)

      status 202
      json deployment.slice("deploymentId", "externalRef", "stackSlug", "status", "endpoints", "runtimeMetadata")
    end

    get "/v1/deployments/:id" do
      deployment = settings.store.fetch(params[:id])
      halt 404, json(error: "not_found") unless deployment

      json deployment
    end

    post "/v1/deployments/:id/actions/start" do
      mutate_status(params[:id], "running", "deployment start requested")
    end

    post "/v1/deployments/:id/actions/stop" do
      mutate_status(params[:id], "stopped", "deployment stop requested")
    end

    post "/v1/deployments/:id/actions/restart" do
      mutate_status(params[:id], "running", "deployment restart requested")
    end

    post "/v1/deployments/:id/actions/reconfigure" do
      deployment = settings.store.update(params[:id]) do |record|
        record["config"] = parse_json_body.fetch("config", {})
        record["status"] = "running"
        settings.store.append_log(record, "deployment reconfigured")
      end
      halt 404, json(error: "not_found") unless deployment

      status 202
      json deployment.slice("deploymentId", "status", "updatedAt")
    end

    get "/v1/deployments/:id/logs" do
      deployment = settings.store.fetch(params[:id])
      halt 404, json(error: "not_found") unless deployment

      tail = params.fetch("tail", 200).to_i
      json deploymentId: params[:id], logs: Array(deployment["logs"]).last(tail).join("\n")
    end

    delete "/v1/deployments/:id" do
      deployment = settings.store.destroy(params[:id])
      halt 404, json(error: "not_found") unless deployment

      status 202
      json deployment.slice("deploymentId", "status", "updatedAt")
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

    def mutate_status(deployment_id, new_status, log_message)
      deployment = settings.store.update(deployment_id) do |record|
        record["status"] = new_status
        settings.store.append_log(record, log_message)
      end
      halt 404, json(error: "not_found") unless deployment

      status 202
      json deployment.slice("deploymentId", "status", "updatedAt")
    end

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
