# frozen_string_literal: true

class ContainerProvisionJob < ApplicationJob
  queue_as :default

  def perform(project_id, user_id: nil, auto_start: true)
    project = Project.find(project_id)
    user = user_id ? User.find(user_id) : project.created_by

    # Use cloud worker provisioning if tenant has an active cloud provider
    if project.tenant.cloud_providers.active.any?
      provision_cloud_worker(project, user)
    else
      provision_local_container(project, user, auto_start)
    end
  end

  private

  def provision_cloud_worker(project, user)
    result = Workers::Provisioner.call(project: project, user: user)

    if result.failure?
      Rails.logger.error("Failed to provision cloud worker for project #{project.id}: #{result.errors.join(', ')}")
    end
  end

  def provision_local_container(project, user, auto_start)
    result = Containers::Provisioner.call(project: project, user: user)

    if result.success? && auto_start
      Containers::Launcher.call(container: result.data)
      Containers::NginxUpdater.call
    elsif result.failure?
      Rails.logger.error("Failed to provision container for project #{project.id}: #{result.errors.join(', ')}")
    end
  end
end
