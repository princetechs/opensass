# frozen_string_literal: true

module PolarConfig
  class << self
    def access_token
      ENV.fetch("POLAR_ACCESS_TOKEN", "")
    end

    def webhook_secret
      ENV.fetch("POLAR_WEBHOOK_SECRET", "")
    end

    def organization_id
      ENV.fetch("POLAR_ORGANIZATION_ID", "")
    end

    def api_base
      ENV.fetch("POLAR_API_BASE", "https://api.polar.sh/v1")
    end

    def configured?
      access_token.present?
    end
  end
end
