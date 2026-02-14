# frozen_string_literal: true

module Containers
  class Launcher < BaseService
    def initialize(container:, restart: false)
      super()
      @container = container
      @restart = restart
    end

    private

    def perform
      validate_container!

      if @restart && @container.running?
        restart_service
      else
        start_service
      end

      update_project_status
      NginxUpdater.call
      @result = @container
    rescue StandardError => e
      @container.fail! if @container.may_fail?
      add_error(e.message)
      raise ActiveRecord::Rollback
    end

    def validate_container!
      add_error("Container not found") unless @container
      add_error("Cannot start container in #{@container.status} state") unless can_start?
      raise ActiveRecord::Rollback if errors.any?
    end

    def can_start?
      @container.created? || @container.stopped? || (@restart && @container.running?)
    end

    def start_service
      service_name = service_name_for(@container)
      Docker::SwarmClient.instance.start_service(service_name)
      @container.start!
    end

    def restart_service
      service_name = service_name_for(@container)
      Docker::SwarmClient.instance.stop_service(service_name)
      sleep 2
      Docker::SwarmClient.instance.start_service(service_name)
      @container.restart!
    end

    def update_project_status
      project = @container.project
      project.start! if project.may_start?
    end

    def service_name_for(container)
      project = container.project
      "openclaw-#{project.tenant.subdomain}-#{project.id}"
    end
  end
end
