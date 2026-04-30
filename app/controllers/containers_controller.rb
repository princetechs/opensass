# frozen_string_literal: true

class ContainersController < BaseController
  before_action :set_project
  before_action :set_container

  def show
    @logs = fetch_logs if @container&.running?
  end

  def start
    if @project.orchestrator_managed?
      result = orchestrator_action(:start_deployment)
      redirect_to project_path(@project), notice: result.success? ? "Deployment start requested." : result.errors.join(", ")
    elsif @container
      result = Containers::Launcher.call(container: @container)
      redirect_to project_path(@project),
                  notice: result.success? ? "Container started." : result.errors.join(", ")
    else
      redirect_to project_path(@project), alert: "No container to start."
    end
  end

  def stop
    if @project.orchestrator_managed?
      result = orchestrator_action(:stop_deployment)
      redirect_to project_path(@project), notice: result.success? ? "Deployment stop requested." : result.errors.join(", ")
    elsif @container&.running?
      result = Containers::Stopper.call(container: @container)
      redirect_to project_path(@project),
                  notice: result.success? ? "Container stopped." : result.errors.join(", ")
    else
      redirect_to project_path(@project), alert: "Container is not running."
    end
  end

  def restart
    if @project.orchestrator_managed?
      result = orchestrator_action(:restart_deployment)
      redirect_to project_path(@project), notice: result.success? ? "Deployment restart requested." : result.errors.join(", ")
    elsif @container&.running?
      result = Containers::Launcher.call(container: @container, restart: true)
      redirect_to project_path(@project),
                  notice: result.success? ? "Container restarted." : result.errors.join(", ")
    else
      redirect_to project_path(@project), alert: "Container is not running."
    end
  end

  def reconfigure
    if @project.orchestrator_managed?
      result = orchestrator_action(:reconfigure_deployment, project: @project, user: current_user)
      redirect_to project_path(@project), notice: result.success? ? "Deployment reconfiguration requested." : result.errors.join(", ")
    elsif @container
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
    if @project.orchestrator_managed?
      result = orchestrator_action(:fetch_logs, tail: 100)
      return result.data.fetch("logs", "") if result.success?
      return result.errors.join("\n")
    end

    return "" unless @container&.docker_id

    result = Containers::LogsFetcher.call(container: @container)
    result.success? ? result.data : result.errors.join("\n")
  end

  def orchestrator_action(action, **kwargs)
    client = Orchestrator::Client.new
    deployment_id = @project.orchestrator_deployment_id
    payload = kwargs.empty? ? [deployment_id] : [deployment_id, **kwargs]
    data = client.public_send(action, *payload)
    Orchestrator::StateSync.call(project: @project, payload: data)
    Orchestrator::Result.new(success: true, data: data)
  rescue Orchestrator::Client::Error => e
    Orchestrator::Result.new(success: false, errors: [e.message])
  end
end
