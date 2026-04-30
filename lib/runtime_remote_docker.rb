# frozen_string_literal: true

require "shellwords"
require "tempfile"
require "time"
require "net/ssh"
require "net/scp"
require_relative "./worker_store"

module StackOrchestrator
  class RuntimeRemoteDocker
    IMAGE = ENV.fetch("OPENCLAW_IMAGE", "ghcr.io/openclaw/openclaw:latest")

    def initialize(worker_store: WorkerStore.new)
      @worker_store = worker_store
    end

    def deploy_openclaw!(deployment, worker:)
      rendered = StackRenderers::OpenClaw.new(deployment).render
      name = container_name_for(deployment)
      port = 18789
      ssh(worker) do |session|
        install_docker(session)
        session.exec!("sudo docker pull #{IMAGE}")
        session.exec!("sudo docker rm -f #{Shellwords.escape(name)} >/dev/null 2>&1 || true")
        session.exec!("sudo docker volume create #{Shellwords.escape("#{name}-data")}")
        run = [
          "sudo docker run -d",
          "--name #{Shellwords.escape(name)}",
          "--restart unless-stopped",
          "-p #{port}:18789",
          "-v #{Shellwords.escape("#{name}-data")}:/home/node/.openclaw",
          "--memory #{deployment.dig("plan", "memoryMb") || 1536}m",
          "--cpus #{deployment.dig("plan", "cpus") || 0.75}",
          rendered[:env_vars].map { |k, v| "-e #{Shellwords.escape("#{k}=#{v}")}" }.join(" "),
          IMAGE,
          "node openclaw.mjs gateway --bind lan --port 18789 --allow-unconfigured"
        ].join(" ")
        container_id = session.exec!(run).to_s.strip
        write_remote_file(session, rendered[:config_json], "/tmp/openclaw-config.json")
        session.exec!("sudo docker cp /tmp/openclaw-config.json #{Shellwords.escape(name)}:/tmp/openclaw-config.json")
        if rendered[:auth_profiles_json]
          write_remote_file(session, rendered[:auth_profiles_json], "/tmp/auth-profiles.json")
          session.exec!("sudo docker exec #{Shellwords.escape(name)} mkdir -p /home/node/.openclaw/agents/main/agent")
          session.exec!("sudo docker cp /tmp/auth-profiles.json #{Shellwords.escape(name)}:/home/node/.openclaw/agents/main/agent/auth-profiles.json")
        end
        session.exec!("sudo docker exec #{Shellwords.escape(name)} cp /tmp/openclaw-config.json /home/node/.openclaw/openclaw.json")
        session.exec!("sudo docker exec #{Shellwords.escape(name)} mkdir -p /home/node/.openclaw/credentials")
        write_remote_file(session, '{"version":1,"allowFrom":[]}', "/tmp/telegram-allowFrom.json")
        session.exec!("sudo docker cp /tmp/telegram-allowFrom.json #{Shellwords.escape(name)}:/home/node/.openclaw/credentials/telegram-allowFrom.json")
        session.exec!("sudo docker exec #{Shellwords.escape(name)} chown -R node:node /home/node/.openclaw")
        session.exec!("sudo docker restart #{Shellwords.escape(name)}")
        {
          "status" => "running",
          "runtimeMetadata" => {
            "workerId" => worker.fetch("workerId"),
            "containerName" => name,
            "containerId" => container_id[0, 12],
            "hostPort" => port,
            "runtime" => "remote_docker",
            "image" => IMAGE,
            "publicIp" => worker["publicIp"]
          },
          "endpoints" => {
            "web" => "http://#{worker.fetch("publicIp")}:#{port}",
            "api" => "http://#{worker.fetch("publicIp")}:#{port}/api",
            "gateway" => "http://#{worker.fetch("publicIp")}:#{port}"
          },
          "logs" => ["[#{Time.now.utc.iso8601}] OpenClaw deployed on remote worker #{worker.fetch("workerId")}"]
        }
      end
    end

    def start!(deployment)
      mutate_container(deployment, "sudo docker start #{Shellwords.escape(container_name_for(deployment))}", "running")
    end

    def stop!(deployment)
      mutate_container(deployment, "sudo docker stop #{Shellwords.escape(container_name_for(deployment))}", "stopped")
    end

    def restart!(deployment)
      mutate_container(deployment, "sudo docker restart #{Shellwords.escape(container_name_for(deployment))}", "running")
    end

    def destroy!(deployment)
      worker = worker_for(deployment)
      ssh(worker) do |session|
        name = container_name_for(deployment)
        session.exec!("sudo docker stop #{Shellwords.escape(name)} >/dev/null 2>&1 || true")
        session.exec!("sudo docker rm -f #{Shellwords.escape(name)} >/dev/null 2>&1 || true")
        session.exec!("sudo docker volume rm #{Shellwords.escape("#{name}-data")} >/dev/null 2>&1 || true")
      end
      { "status" => "destroyed" }
    end

    def logs(deployment, tail: 200)
      worker = worker_for(deployment)
      output = nil
      ssh(worker) do |session|
        output = session.exec!("sudo docker logs --tail #{tail.to_i} #{Shellwords.escape(container_name_for(deployment))} 2>&1")
      end
      { "logs" => output.to_s }
    end

    private

    def mutate_container(deployment, command, status)
      worker = worker_for(deployment)
      ssh(worker) { |session| session.exec!(command) }
      { "status" => status }
    end

    def worker_for(deployment)
      worker = @worker_store.find(deployment.dig("runtimeMetadata", "workerId"))
      raise "Remote worker not found" unless worker

      worker
    end

    def ssh(worker, &block)
      Net::SSH.start(worker.fetch("publicIp"), worker.fetch("sshUser"), key_data: [worker.fetch("sshPrivateKey")], timeout: 30, non_interactive: true, verify_host_key: :never, &block)
    end

    def install_docker(ssh)
      [
        "which docker > /dev/null 2>&1 && echo ok || (sudo yum install -y docker 2>/dev/null || sudo dnf install -y docker 2>/dev/null || (curl -fsSL https://get.docker.com | sh))",
        "sudo systemctl enable docker",
        "sudo systemctl start docker"
      ].each { |cmd| ssh.exec!(cmd) }
    end

    def write_remote_file(ssh, content, path)
      tmp = Tempfile.new("stack-orchestrator")
      tmp.write(content)
      tmp.close
      ssh.scp.upload!(tmp.path, path)
    ensure
      tmp&.unlink
    end

    def container_name_for(deployment)
      "openclaw-#{deployment.fetch("externalRef")}"
    end
  end
end
