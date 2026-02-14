# frozen_string_literal: true

class ContainersController < BaseController
  before_action :set_project
  before_action :set_container

  def show
    @logs = fetch_logs if @container&.running?
  end

  def start
    if @container
      result = Containers::Launcher.call(container: @container)
      redirect_to project_path(@project),
                  notice: result.success? ? "Container started." : result.errors.join(", ")
    else
      redirect_to project_path(@project), alert: "No container to start."
    end
  end

  def stop
    if @container&.running?
      result = Containers::Stopper.call(container: @container)
      redirect_to project_path(@project),
                  notice: result.success? ? "Container stopped." : result.errors.join(", ")
    else
      redirect_to project_path(@project), alert: "Container is not running."
    end
  end

  def restart
    if @container&.running?
      result = Containers::Launcher.call(container: @container, restart: true)
      redirect_to project_path(@project),
                  notice: result.success? ? "Container restarted." : result.errors.join(", ")
    else
      redirect_to project_path(@project), alert: "Container is not running."
    end
  end

  def reconfigure
    if @container
      # Destroy old container and reprovision with updated config
      Containers::Stopper.call(container: @container) if @container.running?
      Containers::Destroyer.call(container: @container)
      ContainerProvisionJob.perform_later(@project.id, user_id: current_user.id)
      redirect_to project_path(@project), notice: "Container reconfiguring with updated settings..."
    else
      redirect_to project_path(@project), alert: "No container to reconfigure."
    end
  end

  private

  def set_project
    @project = current_tenant.projects.find(params[:project_id])
  end

  def set_container
    @container = @project.container
  end

  def fetch_logs
    return "" unless @container&.docker_id

    worker = @container.worker_node
    if worker&.local? || worker.nil?
      # Local container
      logs = `docker logs #{Shellwords.escape(@container.docker_id)} --tail 100 2>&1`
    else
      # Remote container — fetch via SSH
      require "net/ssh"
      logs = Net::SSH.start(worker.public_ip, worker.ssh_user,
        key_data: [worker.ssh_private_key], timeout: 10) do |ssh|
        ssh.exec!("sudo docker logs #{Shellwords.escape(@container.docker_id)} --tail 100 2>&1")
      end
    end

    logs.to_s.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
  rescue StandardError => e
    "Error fetching logs: #{e.message}"
  end
end
