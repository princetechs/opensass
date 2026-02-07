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
      {
        gateway: {
          mode: OpenSass.config.gateway_mode,
          auth: {
            token: @project.gateway_token
          },
          controlUi: {
            allowInsecureAuth: true
          }
        },
        env: build_api_keys
      }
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
