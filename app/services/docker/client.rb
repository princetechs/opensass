# frozen_string_literal: true

module Docker
  class Client
    class << self
      def instance
        @instance ||= new
      end

      def reset!
        @instance = nil
      end
    end

    def initialize(url: nil)
      @url = url || OpenSass.config.docker_host
      configure_docker
    end

    # Container operations
    def create_container(name:, image:, env: {}, ports: {}, binds: [], memory: nil, cpu: nil, command: nil)
      container_config = {
        "name" => name,
        "Image" => image,
        "Env" => env.map { |k, v| "#{k}=#{v}" },
        "Cmd" => command,
        "ExposedPorts" => ports.transform_values { |_| {} },
        "HostConfig" => {
          "PortBindings" => build_port_bindings(ports),
          "Binds" => binds,
          "Memory" => parse_memory(memory),
          "MemorySwap" => parse_memory(memory) ? parse_memory(memory) * 2 : nil,
          "NanoCpus" => parse_cpu(cpu),
          "RestartPolicy" => { "Name" => "unless-stopped" }
        }.compact
      }.compact

      container = ::Docker::Container.create(container_config)
      container
    rescue ::Docker::Error::DockerError => e
      Rails.logger.error("Docker create error: #{e.message}")
      raise DockerError, e.message
    end

    def start(container_id)
      container = find_container(container_id)
      container.start
      true
    rescue ::Docker::Error::DockerError => e
      Rails.logger.error("Docker start error: #{e.message}")
      raise DockerError, e.message
    end

    def stop(container_id, timeout: 10)
      container = find_container(container_id)
      container.stop(t: timeout)
      true
    rescue ::Docker::Error::DockerError => e
      Rails.logger.error("Docker stop error: #{e.message}")
      raise DockerError, e.message
    end

    def remove(container_id, force: false)
      container = find_container(container_id)
      container.remove(force: force)
      true
    rescue ::Docker::Error::DockerError => e
      Rails.logger.error("Docker remove error: #{e.message}")
      raise DockerError, e.message
    end

    def status(container_id)
      container = find_container(container_id)
      info = container.info
      {
        status: info["State"]["Status"],
        running: info["State"]["Running"],
        started_at: info["State"]["StartedAt"],
        health: info.dig("State", "Health", "Status")
      }
    rescue ::Docker::Error::DockerError => e
      Rails.logger.error("Docker status error: #{e.message}")
      { status: "unknown", running: false, error: e.message }
    end

    def logs(container_id, tail: 100, timestamps: false)
      container = find_container(container_id)
      container.logs(stdout: true, stderr: true, tail: tail, timestamps: timestamps)
    rescue ::Docker::Error::DockerError => e
      Rails.logger.error("Docker logs error: #{e.message}")
      ""
    end

    def container_exists?(container_id)
      find_container(container_id)
      true
    rescue ::Docker::Error::NotFoundError
      false
    end

    def image_exists?(image_name)
      ::Docker::Image.get(image_name)
      true
    rescue ::Docker::Error::NotFoundError
      false
    end

    def pull_image(image_name)
      ::Docker::Image.create("fromImage" => image_name)
      true
    rescue ::Docker::Error::DockerError => e
      Rails.logger.error("Docker pull error: #{e.message}")
      raise DockerError, e.message
    end

    def healthy?
      ::Docker.ping == "OK"
    rescue StandardError
      false
    end

    private

    def configure_docker
      ::Docker.url = @url
      ::Docker.options = { read_timeout: 300, write_timeout: 300 }
    end

    def find_container(container_id)
      ::Docker::Container.get(container_id)
    end

    def build_port_bindings(ports)
      ports.transform_values do |host_port|
        [ { "HostPort" => host_port.to_s } ]
      end
    end

    def parse_memory(memory)
      return nil unless memory

      case memory.to_s
      when /(\d+)g/i then $1.to_i * 1024 * 1024 * 1024
      when /(\d+)m/i then $1.to_i * 1024 * 1024
      when /(\d+)k/i then $1.to_i * 1024
      else memory.to_i
      end
    end

    def parse_cpu(cpu)
      return nil unless cpu

      (cpu.to_f * 1_000_000_000).to_i
    end
  end

  class DockerError < StandardError; end
end
