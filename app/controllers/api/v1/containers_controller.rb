# frozen_string_literal: true

module Api
  module V1
    class ContainersController < BaseController
      before_action :set_project
      before_action :set_container

      def show
        render json: container_json(@container)
      end

      def start
        result = Containers::Launcher.call(container: @container)
        
        if result.success?
          render json: container_json(@container.reload)
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end

      def stop
        result = Containers::Stopper.call(container: @container)
        
        if result.success?
          render json: container_json(@container.reload)
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end

      def restart
        result = Containers::Launcher.call(container: @container, restart: true)
        
        if result.success?
          render json: container_json(@container.reload)
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end

      def logs
        logs = Docker::Client.instance.logs(@container.docker_id, tail: params[:tail] || 100)
        render json: { logs: logs }
      rescue StandardError => e
        render json: { error: e.message }, status: :service_unavailable
      end

      private

      def set_project
        @project = current_tenant.projects.find(params[:project_id])
      end

      def set_container
        @container = @project.container
        render json: { error: "No container" }, status: :not_found unless @container
      end

      def container_json(container)
        {
          id: container.id,
          docker_id: container.docker_id,
          status: container.status,
          host_port: container.host_port,
          health_status: container.health_status,
          started_at: container.started_at,
          stopped_at: container.stopped_at,
          uptime: container.running? ? container.uptime_formatted : nil
        }
      end
    end
  end
end
