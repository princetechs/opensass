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
        stop_swarm_service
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

    def stop_swarm_service
      service_name = service_name_for(@container)
      Docker::SwarmClient.instance.stop_service(service_name)
      @container.stop!
    end

    def update_project_status
      project = @container.project
      project.stop! if project.may_stop?
    end

    def service_name_for(container)
      project = container.project
      "openclaw-#{project.tenant.subdomain}-#{project.id}"
    end
  end
end
