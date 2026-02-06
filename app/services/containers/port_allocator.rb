# frozen_string_literal: true

module Containers
  class PortAllocator
    def self.allocate
      new.allocate
    end

    def allocate
      range = OpenSass.config.port_range
      used_ports = Container.pluck(:host_port).compact

      available = range.to_a - used_ports
      raise NoPortsAvailableError, "No ports available in range #{range}" if available.empty?

      available.sample
    end

    class NoPortsAvailableError < StandardError; end
  end
end
