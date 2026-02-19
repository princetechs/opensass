# frozen_string_literal: true

module Containers
  class ConfigBuilder < BaseService
    def initialize(project:, user: nil)
      super()
      @project = project
      @user = user
    end

    # Returns { config_json:, auth_profiles_json: }
    # auth_profiles_json is nil if no token-based auth is needed
    def call
      {
        config_json: JSON.pretty_generate(build_config),
        auth_profiles_json: build_auth_profiles
      }
    end

    private

    def build_config
      api_keys = build_api_keys
      auth_profile = detect_auth_profile

      config = {
        gateway: {
          mode: OpenSass.config.gateway_mode,
          bind: "lan",
          auth: {
            token: @project.gateway_token
          },
          trustedProxies: ["172.17.0.1", "127.0.0.1"]
        }
      }

      # Only enable webchat/controlUi when explicitly turned on
      if @project.webchat_enabled?
        config[:gateway][:controlUi] = { allowInsecureAuth: true }
      else
        config[:gateway][:controlUi] = { enabled: false }
      end

      # Add env keys (only regular API keys, not tokens)
      config[:env] = api_keys if api_keys.any?

      # Set up auth profile for token-based providers (Claude Max etc)
      if auth_profile
        config[:auth] = {
          profiles: {
            auth_profile[:profile_name] => {
              provider: auth_profile[:provider],
              mode: "token"
            }
          }
        }
        config[:agents] = {
          defaults: { model: { primary: "#{auth_profile[:provider]}/#{auth_profile[:model]}" } }
        }
      elsif (model = default_model_for(api_keys))
        config[:agents] = {
          defaults: { model: { primary: model } }
        }
      end

      # If using platform API key, set sensible defaults (cost-efficient model)
      resolver = ApiKeyResolver.new(user: @user, project: @project)
      if resolver.using_platform_key? && api_keys.any?
        config[:agents] ||= {}
        config[:agents][:defaults] ||= {}
        config[:agents][:defaults][:model] = { primary: "anthropic/claude-sonnet-4-20250514" }
      end

      # Add messaging channels
      channels = {}
      plugins = {}

      telegram_token = @project.settings&.dig("telegram_bot_token")
      if telegram_token.present?
        channels[:telegram] = { enabled: true, botToken: telegram_token }
        plugins[:telegram] = { enabled: true }
      end

      discord_token = @project.settings&.dig("discord_bot_token")
      if discord_token.present?
        channels[:discord] = { enabled: true, token: discord_token }
        plugins[:discord] = { enabled: true }
      end

      if channels.any?
        config[:channels] = channels
        config[:plugins] = { entries: plugins }
      end

      config
    end

    # Build auth-profiles.json for token-based auth (Claude Max, etc)
    def build_auth_profiles
      auth_profile = detect_auth_profile
      return nil unless auth_profile

      JSON.pretty_generate({
        version: 1,
        profiles: {
          auth_profile[:profile_name] => {
            type: "token",
            provider: auth_profile[:provider],
            token: auth_profile[:token]
          }
        },
        lastGood: {
          auth_profile[:provider] => auth_profile[:profile_name]
        }
      })
    end

    # Detect if user has a token-based auth (Claude subscription tokens)
    # sk-ant-oat01-* = Claude Max, sk-ant-sid02-* = Claude subscription
    ANTHROPIC_TOKEN_PREFIXES = %w[sk-ant-oat01- sk-ant-sid02-].freeze

    def detect_auth_profile
      resolver = ApiKeyResolver.new(user: @user, project: @project)
      
      # Check for anthropic_subscription provider (always treat as token)
      subscription_key = resolver.resolve("anthropic_subscription")
      if subscription_key.present?
        return {
          profile_name: "anthropic:claudemax",
          provider: "anthropic",
          model: "claude-sonnet-4-20250514",
          token: subscription_key
        }
      end

      # Check for openai_codex provider (ChatGPT subscription via OAuth)
      codex_key = resolver.resolve("openai_codex")
      if codex_key.present?
        return {
          profile_name: "openai:codex",
          provider: "openai-codex",
          model: "gpt-5.3-codex",
          token: codex_key
        }
      end

      # Check regular anthropic keys for token prefixes (backward compat)
      key = resolver.resolve("anthropic")
      return nil unless key.present?

      if ANTHROPIC_TOKEN_PREFIXES.any? { |prefix| key.start_with?(prefix) }
        {
          profile_name: "anthropic:claudemax",
          provider: "anthropic",
          model: "claude-sonnet-4-20250514",
          token: key
        }
      else
        nil # Regular API key, handled via env
      end
    end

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
        
        # Skip token-based providers — they go in auth-profiles.json
        next if provider == "anthropic_subscription" || provider == "openai_codex"
        next if ANTHROPIC_TOKEN_PREFIXES.any? { |prefix| key.start_with?(prefix) }

        env_var_name = UserApiKey::API_KEY_ENV_MAPPING[provider]
        api_keys[env_var_name] = key if env_var_name
      end

      api_keys
    end
  end
end
