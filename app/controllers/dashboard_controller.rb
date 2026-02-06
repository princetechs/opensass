# frozen_string_literal: true

class DashboardController < BaseController
  def index
    @stats = {
      total_projects: current_tenant&.projects&.count || 0,
      running_containers: Container.joins(project: :tenant)
                                    .where(projects: { tenant: current_tenant })
                                    .running.count,
      pending_projects: current_tenant&.projects&.where(status: "pending")&.count || 0
    }
    @recent_projects = current_tenant&.projects&.includes(:container)&.order(created_at: :desc)&.limit(5) || []
  end

  private
end
