# frozen_string_literal: true

require_relative "./stack_renderers/openclaw"
require_relative "./runtime_local_docker"

module StackOrchestrator
  class DeploymentManager
    def initialize(store: DeploymentStore.new, runtime: RuntimeLocalDocker.new(store: store))
      @store = store
      @runtime = runtime
    end

    def create(payload)
      raise "Only openclaw is supported by the real runtime path right now" unless payload.dig("stack", "slug") == "openclaw"

      deployment = store.create(payload)
      result = runtime.deploy_openclaw!(deployment)
      store.update(deployment.fetch("deploymentId")) do |record|
        merge_result!(record, result)
      end
    end

    def fetch(deployment_id)
      store.fetch(deployment_id)
    end

    def start(deployment_id)
      mutate(deployment_id) { |deployment| runtime.start!(deployment) }
    end

    def stop(deployment_id)
      mutate(deployment_id) { |deployment| runtime.stop!(deployment) }
    end

    def restart(deployment_id)
      mutate(deployment_id) { |deployment| runtime.restart!(deployment) }
    end

    def reconfigure(deployment_id, payload)
      deployment = store.fetch(deployment_id)
      raise "Deployment not found" unless deployment
      raise "Only openclaw reconfigure is supported right now" unless deployment["stackSlug"] == "openclaw"

      store.update(deployment_id) do |record|
        record["config"] = payload.fetch("config", {})
        record["secrets"] = payload.fetch("secrets", record["secrets"] || {})
      end
      result = runtime.deploy_openclaw!(store.fetch(deployment_id))
      store.update(deployment_id) do |record|
        merge_result!(record, result)
        store.append_log(record, "deployment reconfigured")
      end
    end

    def destroy(deployment_id)
      mutate(deployment_id) { |deployment| runtime.destroy!(deployment) }
      store.destroy(deployment_id)
    end

    def logs(deployment_id, tail: 200)
      deployment = store.fetch(deployment_id)
      raise "Deployment not found" unless deployment

      runtime.logs(deployment, tail: tail)
    end

    private

    attr_reader :store, :runtime

    def mutate(deployment_id)
      deployment = store.fetch(deployment_id)
      raise "Deployment not found" unless deployment

      result = yield(deployment)
      store.update(deployment_id) do |record|
        merge_result!(record, result)
        store.append_log(record, "state changed to #{record['status']}") if result["status"]
      end
    end

    def merge_result!(record, result)
      record["status"] = result["status"] if result["status"]
      record["runtimeMetadata"] = (record["runtimeMetadata"] || {}).merge(result["runtimeMetadata"] || {})
      record["endpoints"] = (record["endpoints"] || {}).merge(result["endpoints"] || {})
      Array(result["logs"]).each { |line| store.append_log(record, line.sub(/^\[[^\]]+\]\s*/, "")) }
    end
  end
end
