# frozen_string_literal: true

class ContainerProvisionJob < ApplicationJob
  queue_as :default

  def perform(project_id, auto_start: true)
    project = Project.find(project_id)
    result = Containers::Provisioner.call(project: project)

    if result.success? && auto_start
      Containers::Launcher.call(container: result.data)
    elsif result.failure?
      Rails.logger.error("Failed to provision container for project #{project_id}: #{result.errors.join(', ')}")
    end
  end
end
