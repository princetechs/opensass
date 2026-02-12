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
        restart_container
      else
        start_container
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

    def start_container
      Docker::Client.instance.start(@container.docker_id)
      @container.start!
    end

    def restart_container
      Docker::Client.instance.stop(@container.docker_id)
      Docker::Client.instance.start(@container.docker_id)
      @container.restart!
    end

    def update_project_status
      project = @container.project
      project.start! if project.may_start?
    end
  end
end
