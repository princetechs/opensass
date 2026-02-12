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

      stop_if_running
      remove_container
      mark_removed
      @result = @container
    rescue StandardError => e
      add_error(e.message)
      raise ActiveRecord::Rollback
    end

    def stop_if_running
      return unless @container.running?

      Docker::Client.instance.stop(@container.docker_id)
      @container.stop!
    end

    def remove_container
      return unless Docker::Client.instance.container_exists?(@container.docker_id)

      Docker::Client.instance.remove(@container.docker_id, force: @force)
    end

    def mark_removed
      @container.remove! if @container.may_remove?
      NginxUpdater.call
    end
  end
end
