# frozen_string_literal: true

# DodoPayments Configuration
# Store your API key in Rails credentials:
# rails credentials:edit
#
# dodo_api_key: your_api_key_here
#
# Or use environment variables:
# DODO_PAYMENTS_API_KEY

require "dodopayments"

# Only initialize client if API key is available
if Rails.application.credentials.dodo_api_key.present? || ENV['DODO_PAYMENTS_API_KEY'].present?
  DODO_CLIENT = Dodopayments::Client.new(
    bearer_token: Rails.application.credentials.dodo_api_key || ENV['DODO_PAYMENTS_API_KEY'],
    environment: Rails.env.production? ? "live_mode" : "test_mode"
  )
else
  DODO_CLIENT = nil
  Rails.logger.warn "DodoPayments: API key not configured. Set DODO_PAYMENTS_API_KEY or add dodo_api_key to Rails credentials."
end

# Helper module for common operations
module DodoPaymentsHelper
  class << self
    def client
      DODO_CLIENT
    end

    def configured?
      DODO_CLIENT.present?
    end

    def webhook_secret
      Rails.application.credentials.dig(:dodo_payments, :webhook_secret) || ENV['DODO_PAYMENTS_WEBHOOK_SECRET']
    end
  end
end
