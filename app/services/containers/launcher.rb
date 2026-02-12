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
      docker_id = @container.docker_id
      # Try starting by ID first, then by name pattern
      result = `docker start #{docker_id} 2>&1`.strip
      unless $?.success?
        # Try finding by project pattern
        name = find_container_name
        if name
          result = `docker start #{name} 2>&1`.strip
          raise "Failed to start container: #{result}" unless $?.success?
        else
          raise "Failed to start container: #{result}"
        end
      end
      @container.start!
    end

    def restart_container
      docker_id = @container.docker_id
      name = find_container_name || docker_id
      `docker restart #{name} 2>&1`
      @container.restart!
    end

    def update_project_status
      project = @container.project
      project.start! if project.may_start?
    end

    def find_container_name
      project = @container.project
      # Find any container matching the project ID
      result = `docker ps -a --filter "label=project_id=#{project.id}" --format "{{.Names}}" 2>/dev/null`.strip
      return result unless result.empty?

      # Fallback: search by naming pattern
      pattern = "openclaw-.*-#{project.id}$"
      result = `docker ps -a --format "{{.Names}}" 2>/dev/null`.strip
      result.split("\n").find { |n| n.match?(pattern) }
    end
  end
end
