# frozen_string_literal: true

module Workers
  class Destroyer < BaseService
    def initialize(worker:)
      super()
      @worker = worker
    end

    private

    def perform
      return unless @worker

      provider = Cloud::ProviderFactory.for(@worker.cloud_provider)

      # Stop container first
      if @worker.public_ip.present? && @worker.ssh_key.present? && @worker.running?
        begin
          provider.stop_container(
            public_ip: @worker.public_ip,
            ssh_private_key: @worker.ssh_key
          )
        rescue StandardError => e
          Rails.logger.warn("[Workers::Destroyer] Failed to stop container: #{e.message}")
        end
      end

      # Terminate the server
      if @worker.instance_id.present?
        begin
          provider.destroy_server(@worker.instance_id)
        rescue StandardError => e
          Rails.logger.warn("[Workers::Destroyer] Failed to destroy server: #{e.message}")
        end
      end

      @worker.mark_terminated! if @worker.may_mark_terminated?
      Containers::NginxUpdater.call

      @result = @worker
    end
  end
end
