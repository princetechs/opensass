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

      worker = @container.worker_node

      if @restart && @container.running?
        restart_container(worker)
      else
        start_container(worker)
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

    def start_container(worker)
      name = @container.docker_id

      if worker&.local? || worker.nil?
        result = `docker start #{Shellwords.escape(name)} 2>&1`.strip
        raise "Failed to start container: #{result}" unless $?.success?
      else
        ssh_exec(worker, "sudo docker start #{Shellwords.escape(name)}")
      end

      @container.start!
    end

    def restart_container(worker)
      name = @container.docker_id

      if worker&.local? || worker.nil?
        `docker restart #{Shellwords.escape(name)} 2>&1`
      else
        ssh_exec(worker, "sudo docker restart #{Shellwords.escape(name)}")
      end

      @container.restart!
    end

    def update_project_status
      project = @container.project
      project.start! if project.may_start?
    end

    def ssh_exec(worker, command)
      require "net/ssh"
      Net::SSH.start(worker.public_ip, worker.ssh_user,
        key_data: [worker.ssh_private_key], timeout: 30) do |ssh|
        result = ssh.exec!(command)
        Rails.logger.info("[Launcher] Remote exec on #{worker.public_ip}: #{command} → #{result}")
        result
      end
    end
  end
end
