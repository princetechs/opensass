# frozen_string_literal: true

class ContainerProvisionJob < ApplicationJob
  queue_as :default

  PROVISION_STEPS = {
    finding_server: "Finding the best server for you...",
    starting_server: "Starting your server...",
    installing_agent: "Installing your AI agent...",
    configuring: "Configuring your channels...",
    finalizing: "Almost ready...",
    complete: "Your agent is live!",
    failed: "Something went wrong"
  }.freeze

  # Retry up to 3 times with exponential backoff (30s, 60s, 120s)
  retry_on StandardError, wait: :polynomially_longer, attempts: 3 do |job, error|
    project_id = job.arguments.first
    project = Project.find_by(id: project_id)
    if project
      project.update(provision_step: "failed", provision_log: error.message)
      if project.may_fail?
        project.fail!
        Rails.logger.error("[ContainerProvisionJob] All retries exhausted for project #{project_id}: #{error.message}")
      end
    end
  end

  def perform(project_id, user_id: nil, auto_start: true)
    project = Project.find(project_id)
    user = user_id ? User.find(user_id) : project.created_by

    # Only transition if still pending (idempotent)
    project.provision! if project.may_provision?

    if project.orchestrator_enabled?
      perform_via_orchestrator(project, user)
    else
      perform_via_local_runtime(project, user)
    end
  end

  def perform_via_orchestrator(project, user)
    update_step(project, :finding_server)
    update_step(project, :starting_server)
    update_step(project, :installing_agent)

    response = Orchestrator::Client.new.create_deployment(project: project, user: user)
    deployment_id = response.fetch("deploymentId")
    project.set_orchestrator_deployment_id!(deployment_id)

    container = project.container || project.build_container
    container.assign_attributes(
      docker_id: deployment_id,
      status: "created",
      health_status: "unknown"
    )
    container.save!

    update_step(project, :configuring)
    update_step(project, :finalizing)

    warnings = detect_warnings(project)
    project.update(warnings: warnings.to_json) if warnings.any?

    update_step(project, :complete, "Deployment accepted by orchestrator.")
    Rails.logger.info("Queued orchestrator deployment for project #{project.id}: #{deployment_id}")
  rescue Orchestrator::Client::Error => e
    update_step(project, :failed, e.message)
    raise
  end

  def perform_via_local_runtime(project, user)
    plan = project.server_plan || "standard"

    # Step 1: Find a server
    update_step(project, :finding_server)
    worker_node = Workers::PlacementScheduler.find_slot(plan)

    # Step 2: Server is starting/ready
    update_step(project, :starting_server)

    # Step 3: Deploy container
    update_step(project, :installing_agent)
    result = Containers::SafeDeployer.call(
      project: project,
      user: user,
      worker_node: worker_node,
      plan: plan
    )

    unless result.success?
      update_step(project, :failed, result.errors.join(", "))
      raise "Provision failed: #{result.errors.join(', ')}"
    end

    # Step 4: Configuring
    update_step(project, :configuring)

    # Step 5: Finalize — check for warnings
    update_step(project, :finalizing)
    warnings = detect_warnings(project)
    project.update(warnings: warnings.to_json) if warnings.any?

    # Done
    update_step(project, :complete)

    Rails.logger.info("Successfully provisioned container for project #{project.id} on #{worker_node.cloud_provider&.provider_type} node ##{worker_node.id}")

    # Now that a container is actually deployed, replenish the warm pool
    WarmPoolReplenishJob.perform_later
  end

  private

  def update_step(project, step, log_message = nil)
    project.update(
      provision_step: step.to_s,
      provision_log: log_message || PROVISION_STEPS[step]
    )
  end

  def detect_warnings(project)
    warnings = []
    settings = project.settings || {}

    telegram_token = settings["telegram_bot_token"]
    discord_token = settings["discord_bot_token"]
    telegram_allowed_users = settings["telegram_allowed_users"]
    discord_allowed_users = settings["discord_allowed_users"]

    if telegram_token.blank? && discord_token.blank?
      warnings << { type: "warning", message: "No messaging channel configured. Add a Telegram or Discord bot token in Settings to start chatting with your agent." }
    end

    if telegram_token.present? && (telegram_token.length < 20 || !telegram_token.include?(":"))
      warnings << { type: "warning", message: "Your Telegram bot token looks invalid. It should be in the format 123456789:ABCdefGHI... Get one from @BotFather on Telegram." }
    end

    if discord_token.present? && discord_token.length < 50
      warnings << { type: "warning", message: "Your Discord bot token looks invalid. Get a valid token from the Discord Developer Portal." }
    end

    if project.hermes_agent?
      if telegram_token.present? && telegram_allowed_users.blank?
        warnings << { type: "warning", message: "Hermes Telegram bots should set allowed user IDs. Add Telegram Allowed User IDs in Settings so the bot is not left open." }
      end

      if discord_token.present? && discord_allowed_users.blank?
        warnings << { type: "warning", message: "Hermes Discord bots should set allowed user IDs. Add Discord Allowed User IDs in Settings so access is restricted." }
      end

      provider = (project.created_by || project.tenant&.users&.first)&.user_api_keys&.enabled&.order(updated_at: :desc)&.first&.provider
      if provider == "openai_codex"
        warnings << { type: "error", message: "Hermes deployment does not support ChatGPT/Codex OAuth JSON yet. Use Claude setup token, Anthropic API, OpenAI API, or Gemini API instead." }
      end
    end

    # Check for API key
    api_key = (project.created_by || project.tenant&.users&.first)&.user_api_keys&.first
    using_platform = settings["using_platform_api"]
    if api_key.nil? && !using_platform
      warnings << { type: "error", message: "No AI provider API key configured. Your agent won't be able to respond. Add one in Settings." }
    end

    warnings
  end
end
