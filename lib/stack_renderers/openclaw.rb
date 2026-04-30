# frozen_string_literal: true

require "json"

module StackOrchestrator
  module StackRenderers
    class OpenClaw
      ANTHROPIC_TOKEN_PREFIXES = %w[sk-ant-oat01- sk-ant-sid02-].freeze
      MODEL_PRIORITY = {
        "ANTHROPIC_API_KEY" => "anthropic/claude-sonnet-4-20250514",
        "OPENAI_API_KEY" => "openai/gpt-4o",
        "GEMINI_API_KEY" => "google/gemini-2.5-flash",
        "AZURE_OPENAI_API_KEY" => "azure/gpt-4o"
      }.freeze

      def initialize(payload)
        @payload = payload
      end

      def render
        {
          config_json: JSON.pretty_generate(build_config),
          auth_profiles_json: build_auth_profiles,
          env_vars: build_runtime_env
        }
      end

      private

      attr_reader :payload

      def build_config
        config = {
          gateway: {
            mode: "local",
            bind: "lan",
            auth: { token: gateway_token },
            trustedProxies: ["172.17.0.1", "127.0.0.1"]
          }
        }

        if webchat_enabled?
          config[:gateway][:controlUi] = { allowInsecureAuth: true }
        else
          config[:gateway][:controlUi] = { enabled: false }
        end

        config[:env] = api_env if api_env.any?

        if auth_profile
          config[:auth] = {
            profiles: {
              auth_profile[:profile_name] => {
                provider: auth_profile[:provider],
                mode: auth_profile[:type] || "token"
              }
            }
          }
          config[:agents] = {
            defaults: { model: { primary: "#{auth_profile[:provider]}/#{auth_profile[:model]}" } }
          }
        elsif (model = default_model_for(api_env))
          config[:agents] = {
            defaults: { model: { primary: model } }
          }
        end

        channels = {}
        plugins = {}

        if settings["telegram_bot_token"].to_s != ""
          channels[:telegram] = { enabled: true, botToken: settings["telegram_bot_token"] }
          plugins[:telegram] = { enabled: true }
        end

        if settings["discord_bot_token"].to_s != ""
          channels[:discord] = { enabled: true, token: settings["discord_bot_token"] }
          plugins[:discord] = { enabled: true }
        end

        if channels.any?
          config[:channels] = channels
          config[:plugins] = { entries: plugins }
        end

        config
      end

      def build_auth_profiles
        return nil unless auth_profile

        payload = if auth_profile[:type] == "oauth"
          {
            type: "oauth",
            provider: auth_profile[:provider],
            access: auth_profile[:access],
            refresh: auth_profile[:refresh],
            expires: auth_profile[:expires],
            email: auth_profile[:email]
          }
        else
          {
            type: "token",
            provider: auth_profile[:provider],
            token: auth_profile[:token]
          }
        end

        JSON.pretty_generate({
          version: 1,
          profiles: { auth_profile[:profile_name] => payload },
          lastGood: { auth_profile[:provider] => auth_profile[:profile_name] }
        })
      end

      def build_runtime_env
        {
          "OPENCLAW_GATEWAY_TOKEN" => gateway_token,
          "OPENCLAW_GATEWAY_CONTROLUI_ALLOWINSECUREAUTH" => "true",
          "PROJECT_ID" => external_ref,
          "NODE_OPTIONS" => "--max-old-space-size=#{memory_mb >= 3000 ? 3072 : 1280}",
          "PORT" => "3000"
        }
      end

      def settings
        payload.fetch("config", {})
      end

      def secrets
        payload.fetch("secrets", {})
      end

      def gateway_token
        secrets.fetch("gatewayToken")
      end

      def external_ref
        payload.fetch("externalRef")
      end

      def memory_mb
        payload.dig("plan", "memoryMb").to_i
      end

      def webchat_enabled?
        payload.dig("capabilities", "webchatEnabled") == true || settings["webchat_enabled"] == true
      end

      def api_env
        secrets.fetch("env", {})
      end

      def auth_profile
        raw = secrets["authProfile"]
        raw.is_a?(Hash) && raw.any? ? raw : nil
      end

      def default_model_for(api_keys)
        MODEL_PRIORITY.each do |env_var, model|
          return model if api_keys[env_var].to_s != ""
        end
        nil
      end
    end
  end
end
