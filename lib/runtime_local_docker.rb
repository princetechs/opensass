# frozen_string_literal: true

require "json"
require "fileutils"
require "open3"
require "shellwords"
require "socket"
require "tempfile"
require "time"

module StackOrchestrator
  class RuntimeLocalDocker
    IMAGE = ENV.fetch("OPENCLAW_IMAGE", "ghcr.io/openclaw/openclaw:latest")
    PORT_RANGE = (ENV.fetch("OPENCLAW_PORT_RANGE_START", "18789").to_i..ENV.fetch("OPENCLAW_PORT_RANGE_END", "18820").to_i)

    def initialize(store: DeploymentStore.new)
      @store = store
    end

    def deploy_openclaw!(deployment)
      rendered = StackRenderers::OpenClaw.new(deployment).render
      port = allocate_port!
      name = container_name_for(deployment)
      volume = "#{name}-data"

      run!("docker pull #{Shellwords.escape(IMAGE)}")
      run!("docker rm -f #{Shellwords.escape(name)} >/dev/null 2>&1 || true")

      env_args = rendered[:env_vars].map { |k, v| "--env #{Shellwords.escape("#{k}=#{v}")}" }.join(" ")
      memory_mb = deployment.dig("plan", "memoryMb").to_i.nonzero? || 1536
      cpus = deployment.dig("plan", "cpus").to_f.nonzero? || 0.75

      cmd = [
        "docker run -d",
        "--name #{Shellwords.escape(name)}",
        "--restart unless-stopped",
        "-p #{port}:18789",
        "-v #{Shellwords.escape(volume)}:/home/node/.openclaw",
        "--memory #{memory_mb}m",
        "--memory-swap #{memory_mb * 2}m",
        "--cpus #{cpus}",
        env_args,
        Shellwords.escape(IMAGE),
        "node openclaw.mjs gateway --bind lan --port 18789 --allow-unconfigured"
      ].join(" ")

      container_id = run!(cmd).strip
      write_container_file!(name, "/tmp/openclaw-config.json", rendered[:config_json])
      if rendered[:auth_profiles_json]
        run!("docker exec #{Shellwords.escape(name)} mkdir -p /home/node/.openclaw/agents/main/agent")
        write_container_file!(name, "/home/node/.openclaw/agents/main/agent/auth-profiles.json", rendered[:auth_profiles_json])
      end
      run!("docker exec #{Shellwords.escape(name)} cp /tmp/openclaw-config.json /home/node/.openclaw/openclaw.json")
      run!("docker exec #{Shellwords.escape(name)} mkdir -p /home/node/.openclaw/credentials")
      write_container_file!(name, "/home/node/.openclaw/credentials/telegram-allowFrom.json", '{"version":1,"allowFrom":[]}')
      run!("docker exec #{Shellwords.escape(name)} chown -R node:node /home/node/.openclaw")
      run!("docker restart #{Shellwords.escape(name)}")

      {
        "status" => "running",
        "runtimeMetadata" => {
          "containerName" => name,
          "containerId" => container_id[0, 12],
          "hostPort" => port,
          "runtime" => "local_docker",
          "image" => IMAGE
        },
        "endpoints" => {
          "web" => "http://#{hostname}:#{port}",
          "api" => "http://#{hostname}:#{port}/api",
          "gateway" => "http://#{hostname}:#{port}"
        },
        "logs" => ["[#{Time.now.utc.iso8601}] OpenClaw deployed on local docker host port #{port}"]
      }
    end

    def start!(deployment)
      run!("docker start #{Shellwords.escape(container_name_for(deployment))}")
      { "status" => "running" }
    end

    def stop!(deployment)
      run!("docker stop #{Shellwords.escape(container_name_for(deployment))}")
      { "status" => "stopped" }
    end

    def restart!(deployment)
      run!("docker restart #{Shellwords.escape(container_name_for(deployment))}")
      { "status" => "running" }
    end

    def destroy!(deployment)
      name = container_name_for(deployment)
      run!("docker stop #{Shellwords.escape(name)} >/dev/null 2>&1 || true")
      run!("docker rm -f #{Shellwords.escape(name)} >/dev/null 2>&1 || true")
      run!("docker volume rm #{Shellwords.escape("#{name}-data")} >/dev/null 2>&1 || true")
      { "status" => "destroyed" }
    end

    def logs(deployment, tail: 200)
      name = container_name_for(deployment)
      stdout, stderr, status = Open3.capture3("bash", "-lc", "docker logs --tail #{tail.to_i} #{Shellwords.escape(name)} 2>&1")
      raise stderr unless status.success? || stdout.to_s != ""

      { "logs" => stdout.to_s }
    end

    private

    attr_reader :store

    def allocate_port!
      persisted_ports = JSON.parse(File.read(ENV.fetch("DEPLOYMENT_STORE_PATH", DeploymentStore::DEFAULT_PATH))).map { |item| item.dig("runtimeMetadata", "hostPort") }.compact.map(&:to_i)
      port = PORT_RANGE.find do |candidate|
        !persisted_ports.include?(candidate) && tcp_port_free?(candidate)
      end
      raise "No free ports available in orchestrator range" unless port

      port
    end

    def tcp_port_free?(port)
      TCPServer.new("127.0.0.1", port).close
      true
    rescue Errno::EADDRINUSE, Errno::EACCES
      false
    end

    def container_name_for(deployment)
      "openclaw-#{deployment.fetch("externalRef")}"
    end

    def write_container_file!(container_name, path, content)
      temp = Tempfile.new("orchestrator")
      temp.write(content)
      temp.close
      run!("docker cp #{Shellwords.escape(temp.path)} #{Shellwords.escape(container_name)}:#{Shellwords.escape(path)}")
    ensure
      temp&.unlink
    end

    def run!(command)
      stdout, stderr, status = Open3.capture3("bash", "-lc", command)
      raise "Command failed: #{command}\n#{stderr}" unless status.success?

      stdout
    end

    def hostname
      ENV.fetch("ORCHESTRATOR_PUBLIC_HOST", "127.0.0.1")
    end
  end
end
