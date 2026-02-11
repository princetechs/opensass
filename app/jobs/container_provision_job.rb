# frozen_string_literal: true

class ContainerProvisionJob < ApplicationJob
  queue_as :default

  def perform(project_id, user_id: nil, auto_start: true)
    project = Project.find(project_id)
    user = user_id ? User.find(user_id) : project.created_by
    result = Containers::Provisioner.call(project: project, user: user)

    if result.success? && auto_start
      Containers::Launcher.call(container: result.data)
      # Update Nginx routing for new container
      system("/home/ec2-user/.openclaw/workspace/opensass/scripts/update-nginx-ports.sh")
    elsif result.failure?
      Rails.logger.error("Failed to provision container for project #{project_id}: #{result.errors.join(', ')}")
    end
  end
end
