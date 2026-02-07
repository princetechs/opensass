# frozen_string_literal: true

class ProjectsController < BaseController
  before_action :set_project, only: [ :show, :edit, :update, :destroy ]

  def index
    @projects = current_tenant.projects.includes(:container).order(created_at: :desc)
  end

  def show
    @container = @project.container
    @llm_configs = @project.llm_configs
  end

  def new
    @project = current_tenant.projects.build
  end

  def create
    @project = current_tenant.projects.build(project_params)
    @project.created_by = current_user

    if @project.save
      ContainerProvisionJob.perform_later(@project.id, user_id: current_user.id)
      redirect_to @project, notice: "Project created. Container provisioning..."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit; end

  def update
    if @project.update(project_params)
      redirect_to @project, notice: "Project updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    Containers::Destroyer.call(container: @project.container) if @project.container
    @project.destroy
    redirect_to projects_path, notice: "Project deleted."
  end

  private

  def set_project
    @project = current_tenant.projects.find(params[:id])
  end

  def project_params
    params.require(:project).permit(:name, :description)
  end
end
