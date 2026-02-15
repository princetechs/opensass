# frozen_string_literal: true

class ContainerProvisionJob < ApplicationJob
  queue_as :default

  def perform(project_id, user_id: nil, auto_start: true)
    project = Project.find(project_id)
    user = user_id ? User.find(user_id) : project.created_by
    project.provision! if project.pending?

    plan = project.server_plan || "standard"

    # Find or create a worker with capacity
    worker_node = Workers::PlacementScheduler.find_slot(plan)

    # Deploy container using the secure service
    result = Containers::SafeDeployer.call(
      project: project,
      user: user,
      worker_node: worker_node,
      plan: plan
    )

    unless result.success?
      project.fail! if project.may_fail?
      Rails.logger.error("Provision failed for project #{project.id}: #{result.errors.join(', ')}")
      return
    end

    Rails.logger.info("Successfully provisioned container for project #{project.id}")

    # Now that a container is actually deployed, replenish the warm pool
    WarmPoolReplenishJob.perform_later
  rescue => e
    project&.fail! if project&.may_fail?
    Rails.logger.error("Provision failed for project #{project_id}: #{e.message}\n#{e.backtrace&.first(5)&.join("\n")}")
  end
end