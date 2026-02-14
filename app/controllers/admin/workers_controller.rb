# frozen_string_literal: true

module Admin
  class WorkersController < ApplicationController
    before_action :require_admin!

    def index
      @workers = WorkerNode.order(created_at: :desc)
    end

    def show
      @worker = WorkerNode.find(params[:id])
    end

    def destroy
      worker = WorkerNode.find(params[:id])
      # Only allow destroying empty remote workers
      if worker.local?
        redirect_to admin_workers_path, alert: "Cannot destroy local manager"
        return
      end

      if worker.container_count > 0
        redirect_to admin_workers_path, alert: "Worker still has containers"
        return
      end

      worker.destroy
      redirect_to admin_workers_path, notice: "Worker removed."
    end

    private

    def require_admin!
      redirect_to root_path, alert: "Not authorized" unless current_user&.admin?
    end
  end
end
