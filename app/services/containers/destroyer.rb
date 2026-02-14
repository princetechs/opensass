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

      remove_service
      mark_removed
      NginxUpdater.call
      @result = @container
    rescue StandardError => e
      add_error(e.message)
      raise ActiveRecord::Rollback
    end

    def remove_service
      service_name = service_name_for(@container)
      client = Docker::SwarmClient.instance
      return unless client.service_exists?(service_name)

      client.remove_service(service_name)
    end

    def mark_removed
      @container.remove! if @container.may_remove?
    end

    def service_name_for(container)
      project = container.project
      "openclaw-#{project.tenant.subdomain}-#{project.id}"
    end
  end
end
