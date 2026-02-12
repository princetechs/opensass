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
      worker = project.worker

      if worker.present?
        destroy_cloud_worker(worker)
      else
        remove_docker_container
      end

      mark_removed
      NginxUpdater.call
      @result = @container
    rescue StandardError => e
      add_error(e.message)
      raise ActiveRecord::Rollback
    end

    def destroy_cloud_worker(worker)
      Workers::Destroyer.call(worker: worker)
    end

    def remove_docker_container
      docker_id = @container.docker_id
      project = @container.project

      # Try by ID
      system("docker stop #{docker_id} 2>/dev/null")
      system("docker rm -f #{docker_id} 2>/dev/null")

      # Also try finding by name pattern (in case ID doesn't match)
      names = `docker ps -a --format "{{.Names}}" 2>/dev/null`.strip.split("\n")
      pattern = /openclaw-.*-#{project.id}$/
      names.select { |n| n.match?(pattern) }.each do |name|
        system("docker stop #{name} 2>/dev/null")
        system("docker rm -f #{name} 2>/dev/null")
      end

      # Clean up config file
      config_path = "/tmp/openclaw-configs/#{container_name_for(project)}.json"
      FileUtils.rm_f(config_path)
    end

    def mark_removed
      @container.remove! if @container.may_remove?
    end

    def container_name_for(project)
      # Match the naming pattern from Provisioner
      subdomain = project.tenant.subdomain
      "openclaw-#{subdomain}-#{project.id}"
    end
  end
end
