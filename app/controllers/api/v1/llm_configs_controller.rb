# frozen_string_literal: true

module Api
  module V1
    class LlmConfigsController < BaseController
      before_action :set_project
      before_action :set_llm_config, only: [:update, :destroy]

      def index
        configs = @project.llm_configs
        render json: configs.map { |c| llm_config_json(c) }
      end

      def create
        config = @project.llm_configs.build(llm_config_params)

        if config.save
          render json: llm_config_json(config), status: :created
        else
          render json: { errors: config.errors.full_messages }, status: :unprocessable_entity
        end
      end

      def update
        if @llm_config.update(llm_config_params)
          render json: llm_config_json(@llm_config)
        else
          render json: { errors: @llm_config.errors.full_messages }, status: :unprocessable_entity
        end
      end

      def destroy
        @llm_config.destroy
        head :no_content
      end

      private

      def set_project
        @project = current_tenant.projects.find(params[:project_id])
      end

      def set_llm_config
        @llm_config = @project.llm_configs.find(params[:id])
      end

      def llm_config_params
        params.require(:llm_config).permit(:provider, :api_key, :llm_model, :is_primary, :enabled, :settings)
      end

      def llm_config_json(config)
        {
          id: config.id,
          provider: config.provider,
          llm_model: config.llm_model,
          is_primary: config.is_primary,
          enabled: config.enabled,
          has_api_key: config.has_api_key?,
          display_name: config.display_name
        }
      end
    end
  end
end
