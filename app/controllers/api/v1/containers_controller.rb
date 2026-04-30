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
        result = if @project.orchestrator_managed?
          orchestrator_action(:start_deployment)
        else
          Containers::Launcher.call(container: @container)
        end

        if result.success?
          render json: container_json(@container.reload)
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end

      def stop
        result = if @project.orchestrator_managed?
          orchestrator_action(:stop_deployment)
        else
          Containers::Stopper.call(container: @container)
        end

        if result.success?
          render json: container_json(@container.reload)
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end

      def restart
        result = if @project.orchestrator_managed?
          orchestrator_action(:restart_deployment)
        else
          Containers::Launcher.call(container: @container, restart: true)
        end

        if result.success?
          render json: container_json(@container.reload)
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end

      def logs
        if @project.orchestrator_managed?
          result = orchestrator_action(:fetch_logs, tail: params[:tail] || 100)
          if result.success?
            render json: { logs: result.data.fetch("logs", "") }
          else
            render json: { errors: result.errors }, status: :service_unavailable
          end
          return
        end

        worker = @container.worker_node
        tail = params[:tail] || 100

        if worker&.local? || worker.nil?
          log_output = `docker logs #{Shellwords.escape(@container.docker_id)} --tail #{tail.to_i} 2>&1`
        else
          require "net/ssh"
          log_output = Net::SSH.start(worker.public_ip, worker.ssh_user,
            key_data: [worker.ssh_private_key], timeout: 10, verify_host_key: :never) do |ssh|
            ssh.exec!("sudo docker logs #{Shellwords.escape(@container.docker_id)} --tail #{tail.to_i} 2>&1")
          end
        end

        render json: { logs: log_output.to_s.encode("UTF-8", invalid: :replace, undef: :replace, replace: "") }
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
          uptime: container.running? ? container.uptime_formatted : nil,
          orchestrator_deployment_id: @project.orchestrator_deployment_id
        }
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
  end
end
