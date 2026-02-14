# frozen_string_literal: true

module Containers
  class Destroyer < BaseService
    def initialize(container:, force: false)
      super()
      @container = container
      @force = force
    end

    private

    def perform
      return success_response unless @container

      project = @container.project
      worker_node = @container.worker_node

      if worker_node && !worker_node.local?
        destroy_remote_container(worker_node)
      elsif project.worker.present?
        # Legacy: old-style dedicated cloud worker
        destroy_cloud_worker(project.worker)
      else
        remove_docker_container
      end

      deallocate_worker_resources

      mark_removed
      NginxUpdater.call
      @result = @container
    rescue StandardError => e
      add_error(e.message)
      raise ActiveRecord::Rollback
    end

    def destroy_remote_container(worker_node)
      require "net/ssh"
      container_name = @container.docker_id

      Net::SSH.start(worker_node.public_ip, worker_node.ssh_user,
        key_data: [worker_node.ssh_private_key], timeout: 30) do |ssh|
        ssh.exec!("sudo docker stop #{container_name} 2>/dev/null || true")
        ssh.exec!("sudo docker rm -f #{container_name} 2>/dev/null || true")
      end
    rescue => e
      Rails.logger.error("[Destroyer] Failed to remove remote container: #{e.message}")
    end

    def destroy_cloud_worker(worker)
      Workers::Destroyer.call(worker: worker)
    end

    def remove_docker_container
      docker_id = @container.docker_id
      project = @container.project

      system("docker stop #{docker_id} 2>/dev/null")
      system("docker rm -f #{docker_id} 2>/dev/null")

      # Also try finding by name pattern
      names = `docker ps -a --format "{{.Names}}" 2>/dev/null`.strip.split("\n")
      pattern = /openclaw-.*-#{project.id}$/
      names.select { |n| n.match?(pattern) }.each do |name|
        system("docker stop #{name} 2>/dev/null")
        system("docker rm -f #{name} 2>/dev/null")
      end

      config_path = "/tmp/openclaw-configs/#{container_name_for(project)}.json"
      FileUtils.rm_f(config_path)
    end

    def deallocate_worker_resources
      worker_node = @container.worker_node
      return unless worker_node

      memory = @container.memory_mb || 2048
      cpus = @container.cpus || 1.0

      worker_node.decrement!(:allocated_memory_mb, memory)
      worker_node.decrement!(:allocated_cpus, cpus)
      worker_node.decrement!(:container_count)

      # Ensure no negative values
      worker_node.update_columns(
        allocated_memory_mb: [worker_node.allocated_memory_mb, 0].max,
        allocated_cpus: [worker_node.allocated_cpus, 0.0].max,
        container_count: [worker_node.container_count, 0].max
      )

      worker_node.mark_ready! if worker_node.full? && worker_node.may_mark_ready?

      # Schedule drain check for empty remote workers
      if !worker_node.local? && worker_node.container_count <= 0
        WorkerDrainJob.set(wait: 5.minutes).perform_later(worker_node.id)
      end
    end

    def mark_removed
      @container.remove! if @container.may_remove?
    end

    def container_name_for(project)
      subdomain = project.tenant.subdomain
      "openclaw-#{subdomain}-#{project.id}"
    end
  end
end
