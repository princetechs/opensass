# frozen_string_literal: true

module Api
  module V1
    class ProjectsController < BaseController
      before_action :set_project, only: [:show, :update, :destroy]

      def index
        projects = current_tenant.projects.includes(:container)
        render json: projects.map { |p| project_json(p) }
      end

      def show
        render json: project_json(@project, include_details: true)
      end

      def create
        project = current_tenant.projects.build(project_params)
        project.created_by = current_user

        if project.save
          ContainerProvisionJob.perform_later(project.id)
          render json: project_json(project), status: :created
        else
          render json: { errors: project.errors.full_messages }, status: :unprocessable_entity
        end
      end

      def update
        if @project.update(project_params)
          render json: project_json(@project)
        else
          render json: { errors: @project.errors.full_messages }, status: :unprocessable_entity
        end
      end

      def destroy
        Containers::Destroyer.call(container: @project.container) if @project.container
        @project.destroy
        head :no_content
      end

      private

      def set_project
        @project = current_tenant.projects.find(params[:id])
      end

      def project_params
        params.require(:project).permit(:name, :description)
      end

      def project_json(project, include_details: false)
        data = {
          id: project.id,
          name: project.name,
          description: project.description,
          status: project.status,
          created_at: project.created_at,
          updated_at: project.updated_at
        }

        if project.container
          data[:container] = {
            status: project.container.status,
            host_port: project.container.host_port,
            health_status: project.container.health_status
          }
        end

        if include_details
          data[:webchat_url] = project.webchat_url
          data[:api_url] = project.api_url
        end

        data
      end
    end
  end
end
