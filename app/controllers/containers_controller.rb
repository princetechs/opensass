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

    logs = Docker::Client.instance.logs(@container.docker_id, tail: 100)
    # Force UTF-8 encoding and replace invalid characters
    logs.to_s.encode("UTF-8", invalid: :replace, undef: :replace, replace: "")
  rescue StandardError => e
    "Error fetching logs: #{e.message}"
  end
end
