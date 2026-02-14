# frozen_string_literal: true

module Containers
  # Resolves API keys with priority: User keys > Project keys
  class ApiKeyResolver < BaseService
    def initialize(user:, project:)
      super()
      @user = user
      @project = project
    end

    private

    def perform
      @result = all_keys
    end

    public

    # Resolve a single provider's API key
    def resolve(provider)
      # Priority 1: User-level key
      if @user
        user_key = @user.user_api_keys.enabled.find_by(provider: provider)
        return user_key.api_key if user_key&.api_key.present?
      end

      # Priority 2: Project-level key
      if @project
        project_config = @project.llm_configs.enabled.find_by(provider: provider)
        return project_config.api_key if project_config&.has_api_key?
      end

      # Priority 3: Any tenant member's key (fallback)
      if @project&.tenant
        tenant_users = User.joins(:memberships).where(memberships: { tenant_id: @project.tenant_id })
        tenant_users.each do |u|
          next if u == @user # already checked
          key = u.user_api_keys.enabled.find_by(provider: provider)
          return key.api_key if key&.api_key.present?
        end
      end

      # No key found
      nil
    end

    # Get all resolved keys as a hash
    def all_keys
      keys = {}

      UserApiKey::PROVIDERS.each do |provider|
        key = resolve(provider)
        keys[provider] = key if key.present?
      end

      keys
    end
  end
end
