# frozen_string_literal: true

module Orchestrator
  class PayloadBuilder
    def initialize(project:, user: nil)
      @project = project
      @user = user || project.created_by
    end

    def create_deployment_payload
      {
        externalRef: project.id.to_s,
        stack: {
          slug: stack_slug,
          version: "v1"
        },
        plan: {
          slug: project.server_plan || "standard",
          memoryMb: memory_mb,
          cpus: cpus
        },
        placement: {
          providerPriority: provider_priority,
          region: project.server_region,
          dedicated: dedicated?,
          allowSharedWorker: !dedicated?
        },
        config: project.settings || {},
        capabilities: {
          webchatEnabled: project.webchat_enabled?,
          agentStack: project.agent_stack,
          projectName: project.name
        }
      }
    end

    def reconfigure_payload
      {
        config: project.settings || {},
        capabilities: {
          webchatEnabled: project.webchat_enabled?,
          agentStack: project.agent_stack,
          projectName: project.name
        }
      }
    end

    private

    attr_reader :project, :user

    def stack_slug
      case project.agent_stack
      when "openclaw" then "openclaw"
      when "hermes" then "hermes-agent"
      else project.agent_stack.to_s
      end
    end

    def memory_mb
      case project.server_plan
      when "pro" then 3584
      when "pass" then 1024
      else 1536
      end
    end

    def cpus
      case project.server_plan
      when "pro" then 2.0
      when "pass" then 0.5
      else 0.75
      end
    end

    def dedicated?
      project.server_plan == "pro"
    end

    def provider_priority
      preferred = project.settings&.dig("provider_priority")
      return preferred if preferred.is_a?(Array) && preferred.any?

      %w[hetzner aws oracle]
    end
  end
end
