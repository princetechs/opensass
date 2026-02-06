# frozen_string_literal: true

class ContainerHealthJob < ApplicationJob
  queue_as :default

  def perform(container_id)
    container = Container.find_by(id: container_id)
    return unless container&.running?

    result = Containers::HealthChecker.call(container: container)

    if result.success?
      schedule_next_check(container)
    else
      Rails.logger.warn("Health check failed for container #{container_id}: #{result.errors.join(', ')}")
    end
  end

  private

  def schedule_next_check(container)
    return unless container.running?

    self.class.set(wait: health_check_interval).perform_later(container.id)
  end

  def health_check_interval
    5.minutes
  end
end
