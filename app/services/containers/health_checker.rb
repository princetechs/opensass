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

      status = check_docker_status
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

    def check_docker_status
      status_info = Docker::Client.instance.status(@container.docker_id)

      if status_info[:running]
        status_info[:health] || "healthy"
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
  end
end
