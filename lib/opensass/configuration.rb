# frozen_string_literal: true

module OpenSass
  class << self
    def config
      @config ||= Configuration.new
    end

    def configure
      yield(config) if block_given?
    end
  end

  class Configuration
    attr_accessor :app_name,
                  :app_domain,
                  :docker_host,
                  :openclaw_image,
                  :port_range_start,
                  :port_range_end,
                  :container_memory_limit,
                  :container_cpu_limit,
                  :gateway_mode,
                  :orchestrator_api_url,
                  :orchestrator_api_token,
                  :orchestrator_enabled

    def initialize
      @app_name = "OpenClawSaaS"
      @app_domain = "localhost"
      @docker_host = "unix:///var/run/docker.sock"
      @openclaw_image = "ghcr.io/openclaw/openclaw:latest"
      @port_range_start = 19000
      @port_range_end = 20000
      @container_memory_limit = "1g"
      @container_cpu_limit = 1.0
      @gateway_mode = "local"
      @orchestrator_api_url = nil
      @orchestrator_api_token = nil
      @orchestrator_enabled = false
    end

    def port_range
      port_range_start..port_range_end
    end
  end
end
