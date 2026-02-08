# frozen_string_literal: true

# Lograge Configuration for Structured Logging
#
# Produces single-line JSON log entries for each request.
# Ideal for log aggregation tools like CloudWatch, Datadog, Splunk, etc.

Rails.application.configure do
  config.lograge.enabled = true

  # Use JSON format for structured logging
  config.lograge.formatter = Lograge::Formatters::Json.new

  # Add custom data to log entries
  config.lograge.custom_options = lambda do |event|
    {
      time: Time.current.iso8601,
      host: event.payload[:host],
      remote_ip: event.payload[:remote_ip],
      user_id: event.payload[:user_id],
      tenant_id: event.payload[:tenant_id],
      request_id: event.payload[:request_id],
      user_agent: event.payload[:user_agent]
    }.compact
  end

  # Include exception data in logs
  config.lograge.custom_payload do |controller|
    {
      host: controller.request.host,
      remote_ip: controller.request.remote_ip,
      user_id: controller.respond_to?(:current_user) ? controller.current_user&.id : nil,
      tenant_id: controller.respond_to?(:current_tenant) ? controller.current_tenant&.id : nil,
      request_id: controller.request.request_id,
      user_agent: controller.request.user_agent
    }
  end
end
