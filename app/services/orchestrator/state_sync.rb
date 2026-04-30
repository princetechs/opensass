# frozen_string_literal: true

module Orchestrator
  class StateSync
    STATUS_MAP = {
      "accepted" => { project: "provisioning", container: "created", health: "unknown" },
      "queued" => { project: "provisioning", container: "created", health: "unknown" },
      "provisioning" => { project: "provisioning", container: "created", health: "starting" },
      "running" => { project: "running", container: "running", health: "healthy" },
      "stopped" => { project: "stopped", container: "stopped", health: "unknown" },
      "failed" => { project: "error", container: "error", health: "unhealthy" },
      "error" => { project: "error", container: "error", health: "unhealthy" },
      "destroyed" => { project: "error", container: "removed", health: "unknown" }
    }.freeze

    def self.call(project:, payload: nil)
      new(project: project, payload: payload).call
    end

    def initialize(project:, payload: nil)
      @project = project
      @payload = payload
    end

    def call
      data = payload || fetch_remote_payload
      return nil unless data

      container = project.container || project.build_container
      status_info = STATUS_MAP.fetch(data["status"].to_s, STATUS_MAP["accepted"])

      container.assign_attributes(
        docker_id: data.dig("runtimeMetadata", "containerId") || data["deploymentId"] || project.orchestrator_deployment_id,
        status: status_info[:container],
        health_status: status_info[:health],
        host_port: data.dig("runtimeMetadata", "hostPort") || container.host_port
      )
      set_container_timestamps(container, status_info[:container])
      container.save!

      apply_project_state(status_info[:project])
      project.set_orchestrator_deployment_id!(data["deploymentId"]) if data["deploymentId"].present? && project.orchestrator_deployment_id.blank?
      data
    end

    private

    attr_reader :project, :payload

    def fetch_remote_payload
      return nil if project.orchestrator_deployment_id.blank?

      Orchestrator::Client.new.fetch_deployment(project.orchestrator_deployment_id)
    end

    def set_container_timestamps(container, container_state)
      case container_state
      when "running"
        container.started_at ||= Time.current
        container.stopped_at = nil
      when "stopped"
        container.stopped_at ||= Time.current
      when "removed"
        container.stopped_at ||= Time.current
      end
    end

    def apply_project_state(target_state)
      case target_state
      when "running"
        project.start! if project.may_start?
      when "stopped"
        project.stop! if project.may_stop?
      when "error"
        project.fail! if project.may_fail?
      when "provisioning"
        project.provision! if project.may_provision?
      end
    end
  end
end
