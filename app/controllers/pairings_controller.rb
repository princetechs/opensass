# frozen_string_literal: true

class PairingsController < BaseController
  before_action :set_project
  before_action :ensure_container

  def index
    @pairing_manager = Containers::PairingManager.new(@container)
    @pending_pairings = @pairing_manager.list_pending
    @approved_pairings = @pairing_manager.list_approved
  end

  def approve
    @pairing_manager = Containers::PairingManager.new(@container)
    
    if @pairing_manager.approve(params[:id])
      redirect_to project_pairings_path(@project), notice: "Pairing approved successfully."
    else
      redirect_to project_pairings_path(@project), alert: "Failed to approve pairing."
    end
  end

  def revoke
    @pairing_manager = Containers::PairingManager.new(@container)
    
    if @pairing_manager.revoke(params[:id])
      redirect_to project_pairings_path(@project), notice: "Pairing revoked successfully."
    else
      redirect_to project_pairings_path(@project), alert: "Failed to revoke pairing."
    end
  end

  private

  def set_project
    @project = current_tenant.projects.find(params[:project_id])
  end

  def ensure_container
    @container = @project.container
    
    unless @container
      redirect_to @project, alert: "No container found for this project."
    end
  end
end