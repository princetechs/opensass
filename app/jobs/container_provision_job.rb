# frozen_string_literal: true

class ContainerProvisionJob < ApplicationJob
  queue_as :default

  # Retry up to 3 times with exponential backoff (30s, 60s, 120s)
  retry_on StandardError, wait: :polynomially_longer, attempts: 3 do |job, error|
    project_id = job.arguments.first
    project = Project.find_by(id: project_id)
    if project&.may_fail?
      project.fail!
      Rails.logger.error("[ContainerProvisionJob] All retries exhausted for project #{project_id}: #{error.message}")
    end
  end

  def perform(project_id, user_id: nil, auto_start: true)
    project = Project.find(project_id)
    user = user_id ? User.find(user_id) : project.created_by

    # Only transition if still pending (idempotent)
    project.provision! if project.may_provision?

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
      # Raise to trigger retry_on instead of silently failing
      raise "Provision failed: #{result.errors.join(', ')}"
    end

    Rails.logger.info("Successfully provisioned container for project #{project.id} on #{worker_node.cloud_provider&.provider_type} node ##{worker_node.id}")

    # Now that a container is actually deployed, replenish the warm pool
    WarmPoolReplenishJob.perform_later
  end
end
