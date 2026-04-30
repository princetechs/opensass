# frozen_string_literal: true

require_relative "./stack_renderers/openclaw"
require_relative "./runtime_local_docker"
require_relative "./runtime_remote_docker"
require_relative "./placement_scheduler"
require_relative "./worker_store"

module StackOrchestrator
  class DeploymentManager
    def initialize(store: DeploymentStore.new, runtime: RuntimeLocalDocker.new(store: store), worker_store: WorkerStore.new, remote_runtime: RuntimeRemoteDocker.new(worker_store: worker_store), placement_scheduler: PlacementScheduler.new(worker_store: worker_store))
      @store = store
      @runtime = runtime
      @remote_runtime = remote_runtime
      @worker_store = worker_store
      @placement_scheduler = placement_scheduler
    end

    def create(payload)
      raise "Only openclaw is supported by the real runtime path right now" unless payload.dig("stack", "slug") == "openclaw"

      deployment = store.create(payload)
      result = if remote_eligible?(deployment)
        worker = placement_scheduler.place!(plan: deployment.fetch("plan", {}), placement: deployment.fetch("placement", {}))
        worker_store.allocate!(worker.fetch("workerId"), memory_mb: deployment.dig("plan", "memoryMb") || 1536, cpus: deployment.dig("plan", "cpus") || 0.75)
        remote_runtime.deploy_openclaw!(deployment, worker: worker)
      else
        runtime.deploy_openclaw!(deployment)
      end
      store.update(deployment.fetch("deploymentId")) do |record|
        merge_result!(record, result)
      end
    end

    def fetch(deployment_id)
      store.fetch(deployment_id)
    end

    def start(deployment_id)
      mutate(deployment_id) { |deployment| runtime_for(deployment).start!(deployment) }
    end

    def stop(deployment_id)
      mutate(deployment_id) { |deployment| runtime_for(deployment).stop!(deployment) }
    end

    def restart(deployment_id)
      mutate(deployment_id) { |deployment| runtime_for(deployment).restart!(deployment) }
    end

    def reconfigure(deployment_id, payload)
      deployment = store.fetch(deployment_id)
      raise "Deployment not found" unless deployment
      raise "Only openclaw reconfigure is supported right now" unless deployment["stackSlug"] == "openclaw"

      store.update(deployment_id) do |record|
        record["config"] = payload.fetch("config", {})
        record["secrets"] = payload.fetch("secrets", record["secrets"] || {})
      end
      refreshed = store.fetch(deployment_id)
      chosen_runtime = runtime_for(refreshed)
      result = if chosen_runtime == remote_runtime
        chosen_runtime.deploy_openclaw!(refreshed, worker: worker_for(refreshed))
      else
        chosen_runtime.deploy_openclaw!(refreshed)
      end
      store.update(deployment_id) do |record|
        merge_result!(record, result)
        store.append_log(record, "deployment reconfigured")
      end
    end

    def destroy(deployment_id)
      mutate(deployment_id) { |deployment| runtime_for(deployment).destroy!(deployment) }
      store.destroy(deployment_id)
    end

    def logs(deployment_id, tail: 200)
      deployment = store.fetch(deployment_id)
      raise "Deployment not found" unless deployment

      runtime_for(deployment).logs(deployment, tail: tail)
    end

    private

    attr_reader :store, :runtime, :remote_runtime, :worker_store, :placement_scheduler

    def mutate(deployment_id)
      deployment = store.fetch(deployment_id)
      raise "Deployment not found" unless deployment

      result = yield(deployment)
      store.update(deployment_id) do |record|
        merge_result!(record, result)
        store.append_log(record, "state changed to #{record['status']}") if result["status"]
      end
    end

    def runtime_for(deployment)
      deployment.dig("runtimeMetadata", "runtime") == "remote_docker" ? remote_runtime : runtime
    end

    def worker_for(deployment)
      worker_id = deployment.dig("runtimeMetadata", "workerId")
      worker_id ? worker_store.find(worker_id) : nil
    end

    def remote_eligible?(deployment)
      return false unless ENV["ORCHESTRATOR_ENABLE_REMOTE_PROVISIONING"] == "true"
      Array(deployment.dig("placement", "providerPriority")).any?
    end

    def merge_result!(record, result)
      record["status"] = result["status"] if result["status"]
      record["runtimeMetadata"] = (record["runtimeMetadata"] || {}).merge(result["runtimeMetadata"] || {})
      record["endpoints"] = (record["endpoints"] || {}).merge(result["endpoints"] || {})
      Array(result["logs"]).each { |line| store.append_log(record, line.sub(/^\[[^\]]+\]\s*/, "")) }
    end
  end
end
