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

  private

  def set_project
    @project = current_tenant.projects.find(params[:project_id])
  end

  def set_container
    @container = @project.container
  end

  def fetch_logs
    return "" unless @container&.docker_id

    Docker::Client.instance.logs(@container.docker_id, tail: 100)
  rescue StandardError => e
    "Error fetching logs: #{e.message}"
  end

end
