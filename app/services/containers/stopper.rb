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

      stop_service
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

    def stop_service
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
