# frozen_string_literal: true

require_relative "../../lib/opensass/configuration"

OpenSass.configure do |config|
  config.app_name = ENV.fetch("APP_NAME", "OpenClawSaaS")
  config.app_domain = ENV.fetch("APP_DOMAIN", "localhost")
  config.docker_host = ENV.fetch("DOCKER_HOST", "unix:///var/run/docker.sock")
  config.openclaw_image = ENV.fetch("OPENCLAW_IMAGE", "ghcr.io/openclaw/openclaw:latest")
  config.port_range_start = ENV.fetch("PORT_RANGE_START", 19000).to_i
  config.port_range_end = ENV.fetch("PORT_RANGE_END", 20000).to_i
  config.container_memory_limit = ENV.fetch("CONTAINER_MEMORY_LIMIT", "2g")
  config.container_cpu_limit = ENV.fetch("CONTAINER_CPU_LIMIT", 1.0).to_f
  config.gateway_mode = ENV.fetch("GATEWAY_MODE", "local")
  config.orchestrator_api_url = ENV["ORCHESTRATOR_API_URL"]
  config.orchestrator_api_token = ENV["ORCHESTRATOR_API_TOKEN"]
  config.orchestrator_enabled = ENV.fetch("ORCHESTRATOR_ENABLED", "false") == "true"
end
