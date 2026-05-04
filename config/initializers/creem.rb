# frozen_string_literal: true

module CreemConfig
  class << self
    def api_key
      ENV.fetch("CREEM_API_KEY", "")
    end

    def webhook_secret
      ENV.fetch("CREEM_WEBHOOK_SECRET", "")
    end

    def api_base
      ENV.fetch("CREEM_API_BASE", "https://api.creem.io/v1")
    end

    def configured?
      api_key.present?
    end
  end
end
