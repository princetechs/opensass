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

      worker = @container.worker_node
      status = check_health(worker)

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

    def check_health(worker)
      if worker&.local? || worker.nil?
        check_local_health
      else
        check_remote_health(worker)
      end
    end

    def check_local_health
      name = @container.docker_id
      running = `docker inspect --format '{{.State.Running}}' #{Shellwords.escape(name)} 2>/dev/null`.strip

      if running == "true"
        check_port_health("localhost", @container.host_port)
      else
        handle_stopped_container
        "unhealthy"
      end
    end

    def check_remote_health(worker)
      require "net/ssh"
      result = Net::SSH.start(worker.public_ip, worker.ssh_user,
        key_data: [worker.ssh_private_key], timeout: 10, verify_host_key: :never) do |ssh|
        ssh.exec!("sudo docker inspect --format '{{.State.Running}}' #{Shellwords.escape(@container.docker_id)} 2>/dev/null")
      end

      if result&.strip == "true"
        check_port_health(worker.public_ip, @container.host_port)
      else
        handle_stopped_container
        "unhealthy"
      end
    rescue Net::SSH::ConnectionTimeout, Errno::ECONNREFUSED, Errno::ETIMEDOUT, Errno::EHOSTUNREACH => e
      # Track consecutive SSH failures on the worker node
      failures = (worker.error_message&.match(/ssh_failures:(\d+)/)&.[](1).to_i || 0) + 1
      worker.update!(error_message: "ssh_failures:#{failures} last:#{e.class}")

      if failures >= 3 && worker.may_mark_error?
        worker.mark_error!
        Rails.logger.error("[HealthChecker] Node ##{worker.id} marked error after #{failures} consecutive SSH failures")
      end

      handle_stopped_container
      "unreachable"
    end

    def check_port_health(host, port)
      return "healthy" unless port

      response = `curl -sf -o /dev/null -w '%{http_code}' --max-time 5 http://#{host}:#{port}/ 2>/dev/null`.strip
      response.start_with?("2", "3") ? "healthy" : "unhealthy"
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
