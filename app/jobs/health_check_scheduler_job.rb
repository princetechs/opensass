# frozen_string_literal: true

class HealthCheckSchedulerJob < ApplicationJob
  queue_as :low

  def perform
    Container.running.find_each do |container|
      ContainerHealthJob.perform_later(container.id)
    end
  end
end
