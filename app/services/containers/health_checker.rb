# frozen_string_literal: true

module Containers
  class HealthChecker < BaseService
    def initialize(container:)
      super()
      @container = container
    end

    private

    def perform
      validate_container!

      project = @container.project
      worker = project.worker

      status = if worker&.running?
        check_cloud_worker_health(worker)
      else
        check_docker_container_status
      end

      update_health_status(status)
      @result = { container: @container, health: status }
    rescue StandardError => e
      add_error(e.message)
      update_health_status("unknown")
    end

    def validate_container!
      add_error("Container not found") unless @container
      add_error("Container not running") unless @container&.running?
      raise ActiveRecord::Rollback if errors.any?
    end

    def check_cloud_worker_health(worker)
      Workers::HealthChecker.call(worker: worker)
      provider = Cloud::ProviderFactory.for(worker.cloud_provider)
      provider.check_container_health(
        public_ip: worker.public_ip,
        ssh_private_key: worker.ssh_key
      )
    end

    def check_docker_container_status
      docker_id = @container.docker_id
      project = @container.project

      # Check if container is running via docker inspect
      name = find_container_name(project) || docker_id
      result = `docker inspect --format '{{.State.Running}}' #{name} 2>/dev/null`.strip

      if result == "true"
        # Also check if the port is responding
        port = @container.host_port
        if port
          health = `curl -sf -o /dev/null -w '%{http_code}' http://localhost:#{port}/ 2>/dev/null`.strip
          health.start_with?("2", "3") ? "healthy" : "unhealthy"
        else
          "healthy"
        end
      else
        handle_stopped_container
        "unhealthy"
      end
    end

    def handle_stopped_container
      @container.stop! if @container.may_stop?
      @container.project.stop! if @container.project.may_stop?
    end

    def update_health_status(status)
      @container.update_health(status)
    end

    def find_container_name(project)
      names = `docker ps -a --format "{{.Names}}" 2>/dev/null`.strip.split("\n")
      pattern = /openclaw-.*-#{project.id}$/
      names.find { |n| n.match?(pattern) }
    end
  end
end
