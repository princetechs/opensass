# frozen_string_literal: true

module Admin
  class WorkersController < ApplicationController
    before_action :require_admin!

    def index
      @workers = Worker.joins(project: :tenant)
                       .where(projects: { tenant_id: current_tenant.id })
                       .includes(:project, :cloud_provider)
                       .order(created_at: :desc)
    end

    def show
      @worker = find_worker
    end

    def destroy
      worker = find_worker
      Workers::Destroyer.call(worker: worker)
      redirect_to admin_workers_path, notice: "Worker terminated."
    end

    private

    def find_worker
      Worker.joins(project: :tenant)
            .where(projects: { tenant_id: current_tenant.id })
            .find(params[:id])
    end

    def require_admin!
      redirect_to root_path, alert: "Not authorized" unless current_user&.admin?
    end
  end
end
