# frozen_string_literal: true

# Sentry Error Tracking Configuration
#
# Set the SENTRY_DSN environment variable to enable error tracking:
#   SENTRY_DSN=https://xxx@xxx.ingest.sentry.io/xxx
#
# Only enabled in production and staging environments.

Sentry.init do |config|
  config.dsn = ENV["SENTRY_DSN"]

  # Enable breadcrumbs for better error context
  config.breadcrumbs_logger = [ :active_support_logger, :http_logger ]

  # Sample 10% of transactions for performance monitoring
  # Adjust this value based on your traffic and Sentry plan
  config.traces_sample_rate = ENV.fetch("SENTRY_TRACES_SAMPLE_RATE", 0.1).to_f

  # Set the environment
  config.environment = Rails.env

  # Only enable in production and staging
  config.enabled_environments = %w[production staging]

  # Include user context (without PII by default)
  config.send_default_pii = false

  # Filter out sensitive parameters
  config.before_send = lambda do |event, hint|
    # Filter sensitive data if needed
    event.request.data&.delete("password")
    event.request.data&.delete("password_confirmation")
    event.request.data&.delete("api_key")
    event
  end
end
