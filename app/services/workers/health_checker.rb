# frozen_string_literal: true

module Workers
  class HealthChecker < BaseService
    def initialize(worker:)
      super()
      @worker = worker
    end

    private

    def perform
      validate!

      provider = Cloud::ProviderFactory.for(@worker.cloud_provider)

      health = provider.check_container_health(
        public_ip: @worker.public_ip,
        ssh_private_key: @worker.ssh_key
      )

      # Update container record if it exists
      container = @worker.project.container
      container&.update_health(health)

      # Handle unhealthy state
      if health == "unhealthy" && @worker.running?
        @worker.project.stop! if @worker.project.may_stop?
        @worker.mark_stopped! if @worker.may_mark_stopped?
      end

      @result = { worker: @worker, health: health }
    end

    def validate!
      add_error("Worker not found") unless @worker
      add_error("Worker not running") unless @worker&.running?
      add_error("No public IP") unless @worker&.public_ip.present?
      raise ActiveRecord::Rollback if errors.any?
    end
  end
end
