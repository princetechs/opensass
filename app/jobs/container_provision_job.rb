# frozen_string_literal: true

class ContainerProvisionJob < ApplicationJob
  queue_as :default

  def perform(project_id, user_id: nil, auto_start: true)
    project = Project.find(project_id)
    user = user_id ? User.find(user_id) : project.created_by

    # Use cloud worker provisioning if any cloud provider is available
    provider = project.tenant.cloud_providers.active.first || CloudProvider.where(tenant_id: nil).active.first

    if provider
      provision_cloud_worker(project, user, provider)
    else
      provision_local_container(project, user)
    end
  end

  private

  def provision_cloud_worker(project, user, provider)
    result = Workers::Provisioner.call(project: project, user: user, cloud_provider: provider)

    if result.failure?
      Rails.logger.error("Failed to provision cloud worker for project #{project.id}: #{result.errors.join(', ')}")
    end
  end

  def provision_local_container(project, user)
    # Provisioner handles everything: docker run, mark running, nginx update
    result = Containers::Provisioner.call(project: project, user: user)

    if result.failure?
      Rails.logger.error("Failed to provision container for project #{project.id}: #{result.errors.join(', ')}")
    end
  end
end
