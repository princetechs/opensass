# frozen_string_literal: true

module Containers
  class ConfigBuilder < BaseService
    def initialize(project:, user: nil)
      super()
      @project = project
      @user = user
    end

    def call
      json_config
    end

    private

    def json_config
      JSON.pretty_generate(build_config)
    end

    def build_config
      api_keys = build_api_keys
      config = {
        gateway: {
          mode: OpenSass.config.gateway_mode,
          bind: "lan",
          auth: {
            token: @project.gateway_token
          },
          controlUi: {
            allowInsecureAuth: true
          },
          trustedProxies: ["172.17.0.0/16", "127.0.0.1"]
        },
        env: api_keys
      }

      # Auto-detect default model based on available API keys
      model = default_model_for(api_keys)
      if model
        config[:agents] = {
          defaults: {
            model: {
              primary: model
            }
          }
        }
      end

      # Add Telegram channel if token provided
      telegram_token = @project.settings&.dig("telegram_bot_token")
      if telegram_token.present?
        config[:channels] = {
          telegram: {
            enabled: true,
            botToken: telegram_token
          }
        }
        config[:plugins] = {
          entries: {
            telegram: { enabled: true }
          }
        }
      end

      config
    end

    # Pick a sensible default model based on which API keys are available
    MODEL_PRIORITY = {
      "ANTHROPIC_API_KEY" => "anthropic/claude-sonnet-4-20250514",
      "OPENAI_API_KEY" => "openai/gpt-4o",
      "GEMINI_API_KEY" => "google/gemini-2.5-flash",
      "AZURE_OPENAI_API_KEY" => "azure/gpt-4o"
    }.freeze

    def default_model_for(api_keys)
      MODEL_PRIORITY.each do |env_var, model|
        return model if api_keys[env_var].present?
      end
      nil
    end

    def build_api_keys
      resolver = ApiKeyResolver.new(user: @user, project: @project)
      api_keys = {}

      UserApiKey::PROVIDERS.each do |provider|
        key = resolver.resolve(provider)
        next unless key

        env_var_name = UserApiKey::API_KEY_ENV_MAPPING[provider]
        api_keys[env_var_name] = key if env_var_name
      end

      api_keys
    end
  end
end
