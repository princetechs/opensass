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

      worker = @container.worker_node

      if worker&.local? || worker.nil?
        stop_local_container
      else
        stop_remote_container(worker)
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

    def stop_local_container
      name = find_local_container_name
      result = `docker stop #{Shellwords.escape(name)} 2>&1`.strip
      Rails.logger.warn("[Stopper] Stop failed: #{result}") unless $?.success?
      @container.stop!
    end

    def stop_remote_container(worker)
      require "net/ssh"
      Net::SSH.start(worker.public_ip, worker.ssh_user,
        key_data: [worker.ssh_private_key], timeout: 30, verify_host_key: :never) do |ssh|
        ssh.exec!("sudo docker stop #{Shellwords.escape(@container.docker_id)} 2>&1")
      end
      @container.stop!
    end

    def update_project_status
      project = @container.project
      project.stop! if project.may_stop?
    end

    def find_local_container_name
      docker_id = @container.docker_id
      # Check if docker_id is a name or short ID
      check = `docker inspect #{Shellwords.escape(docker_id)} --format '{{.Name}}' 2>/dev/null`.strip
      return docker_id if $?.success?

      # Fallback: find by project pattern
      project = @container.project
      names = `docker ps --format "{{.Names}}" 2>/dev/null`.strip.split("\n")
      names.find { |n| n.match?(/openclaw-.*-#{project.id}$/) } || docker_id
    end
  end
end
