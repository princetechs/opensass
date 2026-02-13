# frozen_string_literal: true

module Containers
  class Stopper < BaseService
    def initialize(container:)
      super()
      @container = container
    end

    private

    def perform
      validate_container!

      project = @container.project
      worker = project.worker

      if worker&.running?
        stop_cloud_worker(worker)
      else
        stop_docker_container
      end

      update_project_status
      NginxUpdater.call
      @result = @container
    rescue StandardError => e
      add_error(e.message)
      raise ActiveRecord::Rollback
    end

    def validate_container!
      add_error("Container not found") unless @container
      add_error("Container is not running") unless @container&.running?
      raise ActiveRecord::Rollback if errors.any?
    end

    def stop_cloud_worker(worker)
      provider = Cloud::ProviderFactory.for(worker.cloud_provider)
      provider.stop_container(
        public_ip: worker.public_ip,
        ssh_private_key: worker.ssh_key
      )
      worker.mark_stopped! if worker.may_mark_stopped?
      @container.stop!
    end

    def stop_docker_container
      docker_id = @container.docker_id
      project = @container.project

      # Try by ID first
      result = `docker stop #{docker_id} 2>&1`.strip
      unless $?.success?
        # Try finding by name pattern
        name = find_container_name(project)
        if name
          result = `docker stop #{name} 2>&1`.strip
          Rails.logger.warn("[Stopper] Stop by name #{name}: #{result}") unless $?.success?
        end
      end

      @container.stop!
    end

    def update_project_status
      project = @container.project
      project.stop! if project.may_stop?
    end

    def find_container_name(project)
      names = `docker ps --format "{{.Names}}" 2>/dev/null`.strip.split("\n")
      pattern = /openclaw-.*-#{project.id}$/
      names.find { |n| n.match?(pattern) }
    end
  end
end
