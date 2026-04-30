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
        secrets: build_secrets,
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
        secrets: build_secrets,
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

    def build_secrets
      {
        gatewayToken: project.gateway_token,
        env: build_api_env,
        authProfile: detect_auth_profile
      }.compact
    end

    def build_api_env
      resolver = Containers::ApiKeyResolver.new(user: user, project: project)
      api_keys = {}

      UserApiKey::PROVIDERS.each do |provider|
        key = resolver.resolve(provider)
        next unless key.present?
        next if provider == "anthropic_subscription" || provider == "openai_codex"
        next if anthropic_token_prefix?(key)

        env_var_name = UserApiKey::API_KEY_ENV_MAPPING[provider]
        api_keys[env_var_name] = key if env_var_name.present?
      end

      api_keys
    end

    def detect_auth_profile
      resolver = Containers::ApiKeyResolver.new(user: user, project: project)

      if (subscription_key = resolver.resolve("anthropic_subscription")).present?
        return {
          profile_name: "anthropic:claudemax",
          provider: "anthropic",
          model: "claude-sonnet-4-20250514",
          token: subscription_key,
          type: "token"
        }
      end

      if (codex_key = resolver.resolve("openai_codex")).present?
        return {
          profile_name: "openai:codex",
          provider: "openai-codex",
          model: "gpt-5.3-codex",
          token: codex_key,
          type: "token"
        }
      end

      anthropic_key = resolver.resolve("anthropic")
      return unless anthropic_key.present? && anthropic_token_prefix?(anthropic_key)

      {
        profile_name: "anthropic:claudemax",
        provider: "anthropic",
        model: "claude-sonnet-4-20250514",
        token: anthropic_key,
        type: "token"
      }
    end

    def anthropic_token_prefix?(key)
      key.start_with?("sk-ant-oat01-", "sk-ant-sid02-")
    end
  end
end
