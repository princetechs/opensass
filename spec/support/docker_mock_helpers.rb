# frozen_string_literal: true

module DockerMockHelpers
  def mock_docker_client
    ensure_local_worker_node

    client = instance_double(Docker::Client)
    allow(Docker::Client).to receive(:instance).and_return(client)
    allow(client).to receive(:healthy?).and_return(true)
    client
  end

  def ensure_local_worker_node
    return unless defined?(WorkerNode)

    WorkerNode.find_or_create_by!(instance_id: "local-manager") do |worker|
      worker.public_ip = "127.0.0.1"
      worker.status = "ready"
      worker.instance_type = "local"
      worker.region = "local"
      worker.total_memory_mb = 8192
      worker.allocated_memory_mb = 0
      worker.total_cpus = 4.0
      worker.allocated_cpus = 0.0
      worker.max_containers = 10
      worker.container_count = 0
      worker.launched_at = Time.current
    end
  end

  def stub_container_create(client, container_id: nil)
    container_id ||= SecureRandom.hex(32)
    container = double("Container", id: container_id)
    allow(client).to receive(:create_container).and_return(container)
    container
  end

  def stub_container_lifecycle(client)
    allow(client).to receive(:start).and_return(true)
    allow(client).to receive(:stop).and_return(true)
    allow(client).to receive(:remove).and_return(true)
    allow(client).to receive(:container_exists?).and_return(true)
  end

  def stub_container_status(client, status: "running", running: true, health: "healthy")
    allow(client).to receive(:status).and_return({
      status: status,
      running: running,
      started_at: Time.current.iso8601,
      health: health
    })
  end

  def stub_container_logs(client, logs: "test logs")
    allow(client).to receive(:logs).and_return(logs)
  end

  def stub_image_operations(client)
    allow(client).to receive(:image_exists?).and_return(true)
    allow(client).to receive(:pull_image).and_return(true)
  end
end

RSpec.configure do |config|
  config.include DockerMockHelpers
end
