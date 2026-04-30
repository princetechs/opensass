# frozen_string_literal: true

require "openssl"
require "securerandom"
require_relative "./worker_store"
require_relative "./cloud/provider_factory"

module StackOrchestrator
  class NodeProvisioner
    CAPACITY_MAP = {
      "c7i-flex.large" => { total_memory_mb: 4096, total_cpus: 2.0, max_containers: 2 },
      "m7i-flex.large" => { total_memory_mb: 7168, total_cpus: 1.5, max_containers: 3 },
      "cpx11" => { total_memory_mb: 2048, total_cpus: 2.0, max_containers: 1 },
      "cpx21" => { total_memory_mb: 4096, total_cpus: 3.0, max_containers: 2 },
      "cpx31" => { total_memory_mb: 8192, total_cpus: 4.0, max_containers: 4 }
    }.freeze

    def initialize(worker_store: WorkerStore.new)
      @worker_store = worker_store
    end

    def call(provider_type:, provider_config:, instance_type:)
      ssh_key = generate_ssh_keypair
      provider = Cloud::ProviderFactory.for(provider_type, provider_config)
      capacity = CAPACITY_MAP[instance_type] || CAPACITY_MAP["c7i-flex.large"]

      worker = worker_store.create(
        "providerType" => provider_type,
        "instanceType" => instance_type,
        "region" => provider_config.fetch("region"),
        "sshUser" => provider_config["ssh_user"] || default_ssh_user(provider_type),
        "sshPrivateKey" => ssh_key[:private],
        "totalMemoryMb" => capacity[:total_memory_mb],
        "totalCpus" => capacity[:total_cpus],
        "maxContainers" => capacity[:max_containers]
      )

      begin
        server = provider.create_server(
          name: "stack-worker-#{worker.fetch("workerId")[0, 8]}",
          size: instance_type,
          region: provider_config.fetch("region"),
          ssh_public_key: ssh_key[:public]
        )

        worker_store.update(worker.fetch("workerId")) do |record|
          record["instanceId"] = server[:instance_id]
          record["publicIp"] = server[:public_ip]
          record["privateIp"] = server[:private_ip]
          record["metadata"] = (record["metadata"] || {}).merge(server[:metadata] || {})
        end

        raise "Server did not become SSH-ready in time" unless provider.wait_for_ready(server[:public_ip], timeout: 300)

        worker_store.update(worker.fetch("workerId")) { |record| record["status"] = "ready" }
      rescue StandardError => e
        worker_store.update(worker.fetch("workerId")) do |record|
          record["status"] = "error"
          record["errorMessage"] = e.message
        end
        raise
      end

      worker_store.find(worker.fetch("workerId"))
    end

    private

    attr_reader :worker_store

    def generate_ssh_keypair
      key = OpenSSL::PKey::RSA.new(4096)
      { private: key.to_pem, public: "#{key.ssh_type} #{[key.to_blob].pack('m0')}" }
    end

    def default_ssh_user(provider_type)
      provider_type.to_s == "aws" ? "ec2-user" : "root"
    end
  end
end
