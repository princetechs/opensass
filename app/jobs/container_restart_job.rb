# frozen_string_literal: true

class ContainerRestartJob < ApplicationJob
  queue_as :default

  def perform(container_id)
    container = Container.find_by(id: container_id)
    return unless container&.running?

    result = Containers::Launcher.call(container: container, restart: true)

    unless result.success?
      Rails.logger.error("Failed to restart container #{container_id}: #{result.errors.join(', ')}")
    end
  end
end
