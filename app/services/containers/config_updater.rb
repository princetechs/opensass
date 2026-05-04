module Containers
  class ConfigUpdater
    def self.call(project:)
      container = project.container
      return false unless container

      user = project.created_by || project.tenant.users.first
      build_result = Containers::ConfigBuilder.call(project: project, user: user)

      if container.worker_node&.local?
        update_local(container, project, build_result)
      else
        update_remote(container, project, build_result)
      end
    end

    private

    def self.update_local(container, project, build_result)
      name = container.container_docker_name
      
      # Ensure config directory exists
      system("mkdir -p /tmp/openclaw-configs")
      
      # Write config
      config_path = "/tmp/openclaw-configs/#{name}.json"
      File.write(config_path, build_result[:config_json])
      system("docker cp #{config_path} #{name}:/home/node/.openclaw/openclaw.json")
      system("docker cp #{config_path} #{name}:/tmp/openclaw-config.json")
      
      # Write auth profiles if present
      if build_result[:auth_profiles_json].present?
        auth_path = "/tmp/openclaw-configs/#{name}-auth.json"
        File.write(auth_path, build_result[:auth_profiles_json])
        system("docker exec -u root #{name} mkdir -p /home/node/.openclaw/agents/main/agent")
        system("docker cp #{auth_path} #{name}:/home/node/.openclaw/agents/main/agent/auth-profiles.json")
      end
      
      system("docker exec -u root #{name} chown -R node:node /home/node/.openclaw")
      system("docker restart #{name}")

      # Update nginx to reflect any config changes (e.g. webchat toggle)
      NginxUpdater.call
      true
    end

    def self.update_remote(container, project, build_result)
      wn = container.worker_node
      name = container.container_docker_name
      require "net/ssh"
      
      Net::SSH.start(wn.public_ip, wn.ssh_user, key_data: [wn.ssh_private_key], timeout: 30, verify_host_key: :never) do |ssh|
        # Write config
        ssh.exec!("cat > /tmp/#{name}-config.json << 'OCEOF'\n#{build_result[:config_json]}\nOCEOF")
        ssh.exec!("sudo docker cp /tmp/#{name}-config.json #{name}:/home/node/.openclaw/openclaw.json")
        ssh.exec!("sudo docker cp /tmp/#{name}-config.json #{name}:/tmp/openclaw-config.json")
        
        # Write auth profiles
        if build_result[:auth_profiles_json].present?
          ssh.exec!("cat > /tmp/#{name}-auth.json << 'OCEOF'\n#{build_result[:auth_profiles_json]}\nOCEOF")
          ssh.exec!("sudo docker exec -u root #{name} mkdir -p /home/node/.openclaw/agents/main/agent")
          ssh.exec!("sudo docker cp /tmp/#{name}-auth.json #{name}:/home/node/.openclaw/agents/main/agent/auth-profiles.json")
        end
        
        ssh.exec!("sudo docker exec -u root #{name} chown -R node:node /home/node/.openclaw")
        ssh.exec!("sudo docker restart #{name}")
      end

      # Update nginx to reflect any config changes (e.g. webchat toggle)
      NginxUpdater.call
      true
    end
  end
end