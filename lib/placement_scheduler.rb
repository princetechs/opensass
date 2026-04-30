# frozen_string_literal: true

require "json"
require_relative "./node_provisioner"
require_relative "./worker_store"

module StackOrchestrator
  class PlacementScheduler
    def initialize(worker_store: WorkerStore.new, node_provisioner: NodeProvisioner.new(worker_store: worker_store))
      @worker_store = worker_store
      @node_provisioner = node_provisioner
    end

    def place!(plan:, placement:)
      required_memory = plan.fetch("memoryMb", 1536).to_i
      required_cpus = plan.fetch("cpus", 0.75).to_f
      dedicated = placement["dedicated"] == true

      worker = find_existing(required_memory, required_cpus, dedicated: dedicated, provider_priority: Array(placement["providerPriority"]))
      return worker if worker

      provider_type, provider_config = resolve_provider(Array(placement["providerPriority"]))
      instance_type = default_instance_type(provider_type, required_memory)
      node_provisioner.call(provider_type: provider_type, provider_config: provider_config, instance_type: instance_type)
    end

    private

    attr_reader :worker_store, :node_provisioner

    def find_existing(required_memory, required_cpus, dedicated:, provider_priority:)
      candidates = worker_store.ready.select do |worker|
        next false if dedicated && worker.fetch("containerCount", 0).to_i.positive?

        available_memory = worker.fetch("totalMemoryMb", 0).to_i - worker.fetch("allocatedMemoryMb", 0).to_i
        available_cpus = worker.fetch("totalCpus", 0).to_f - worker.fetch("allocatedCpus", 0).to_f
        available_memory >= required_memory && available_cpus >= required_cpus && worker.fetch("containerCount", 0).to_i < worker.fetch("maxContainers", 1).to_i
      end
      ordered = if provider_priority.any?
        candidates.sort_by { |w| provider_priority.index(w["providerType"]) || 999 }
      else
        candidates
      end
      ordered.first
    end

    def resolve_provider(provider_priority)
      configs = provider_configs
      chosen = provider_priority.find { |type| configs.key?(type) } || configs.keys.first
      raise "No orchestrator cloud providers configured" unless chosen

      [chosen, configs.fetch(chosen)]
    end

    def provider_configs
      @provider_configs ||= begin
        raw = ENV["ORCHESTRATOR_CLOUD_PROVIDERS_JSON"]
        raw = File.read(ENV["ORCHESTRATOR_CLOUD_PROVIDERS_FILE"]) if raw.to_s.empty? && ENV["ORCHESTRATOR_CLOUD_PROVIDERS_FILE"].to_s != ""
        raw.to_s.empty? ? {} : JSON.parse(raw)
      end
    end

    def default_instance_type(provider_type, required_memory)
      case provider_type.to_s
      when "hetzner" then required_memory > 4096 ? "cpx31" : "cpx21"
      when "aws" then required_memory > 4096 ? "m7i-flex.large" : "c7i-flex.large"
      else required_memory > 4096 ? "cpx31" : "cpx21"
      end
    end
  end
end
