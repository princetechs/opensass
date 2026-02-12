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

      status = check_service_status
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

    def check_service_status
      service_name = service_name_for(@container)
      status_info = Docker::SwarmClient.instance.service_status(service_name)

      if status_info[:running]
        "healthy"
      else
        handle_stopped_service
        "unhealthy"
      end
    end

    def handle_stopped_service
      @container.stop! if @container.may_stop?
      @container.project.stop! if @container.project.may_stop?
    end

    def update_health_status(status)
      @container.update_health(status)
    end

    def service_name_for(container)
      project = container.project
      "openclaw-#{project.tenant.subdomain}-#{project.id}"
    end
  end
end
