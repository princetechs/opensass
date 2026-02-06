# frozen_string_literal: true

class LlmConfigsController < BaseController
  before_action :set_project
  before_action :set_llm_config, only: [:edit, :update, :destroy]

  def index
    @llm_configs = @project.llm_configs
  end

  def new
    @llm_config = @project.llm_configs.build
  end

  def create
    @llm_config = @project.llm_configs.build(llm_config_params)

    if @llm_config.save
      redirect_to project_path(@project), notice: "LLM configuration created."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit; end

  def update
    if @llm_config.update(llm_config_params)
      redirect_to project_path(@project), notice: "LLM configuration updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @llm_config.destroy
    redirect_to project_path(@project), notice: "LLM configuration deleted."
  end

  private

  def set_project
    @project = current_tenant.projects.find(params[:project_id])
  end

  def set_llm_config
    @llm_config = @project.llm_configs.find(params[:id])
  end

  def llm_config_params
    params.require(:llm_config).permit(:provider, :api_key, :llm_model, :is_primary, :enabled)
  end

end
