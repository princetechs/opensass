# frozen_string_literal: true

class SeedLocalWorkerNode < ActiveRecord::Migration[8.0]
  def up
    worker = WorkerNode.create!(
      instance_id: "local-manager",
      public_ip: "127.0.0.1",
      status: "ready",
      instance_type: "c7i-flex.large",
      total_memory_mb: 3072,
      total_cpus: 1.5,
      max_containers: 2,
      ssh_user: nil,
      launched_at: Time.current
    )

    # Associate existing containers with the local worker node
    Container.where(worker_node_id: nil).find_each do |container|
      container.update_columns(
        worker_node_id: worker.id,
        memory_mb: 2048,
        cpus: 1.0,
        port: container.host_port
      )
    end

    # Update worker node allocation counts
    active_count = Container.where(worker_node_id: worker.id).where.not(status: "removed").count
    active_memory = active_count * 2048
    active_cpus = active_count * 1.0
    worker.update_columns(
      container_count: active_count,
      allocated_memory_mb: active_memory,
      allocated_cpus: active_cpus
    )
  end

  def down
    WorkerNode.find_by(instance_id: "local-manager")&.destroy
  end
end
