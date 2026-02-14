# frozen_string_literal: true

require 'rails_helper'

RSpec.describe "Task 032: Cancel & Reactivate Subscription", type: :request do
  let(:user) { create(:user, :active_subscriber) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
  let(:project) { create(:project, tenant: tenant, status: "running", created_by: user, subscription_status: "active") }

  before do
    login_as user, scope: :user
    user.current_tenant = tenant
  end

  describe "POST /projects/:id/cancel_subscription" do
    context "with active project" do
      it "cancels the project subscription" do
        post cancel_subscription_project_path(project)
        project.reload
        expect(project.subscription_status).to eq("cancelled")
      end

      it "redirects to project with notice" do
        post cancel_subscription_project_path(project)
        expect(response).to redirect_to(project_path(project))
        expect(flash[:notice]).to include("cancelled")
      end
    end

    context "with already cancelled project" do
      before { project.update!(subscription_status: "cancelled") }

      it "redirects with alert" do
        post cancel_subscription_project_path(project)
        expect(response).to redirect_to(project_path(project))
        expect(flash[:alert]).to be_present
      end
    end
  end

  describe "POST /projects/:id/reactivate_subscription" do
    before { project.update!(subscription_status: "cancelled") }

    it "reactivates the project subscription" do
      post reactivate_subscription_project_path(project)
      project.reload
      expect(project.subscription_status).to eq("active")
    end

    it "redirects to project with notice" do
      post reactivate_subscription_project_path(project)
      expect(response).to redirect_to(project_path(project))
      expect(flash[:notice]).to include("reactivated")
    end
  end

  describe "Project show page" do
    it "shows cancel button for active projects" do
      get project_path(project)
      expect(response.body).to include("Cancel Subscription")
    end

    it "shows reactivate button for cancelled projects" do
      project.update!(subscription_status: "cancelled")
      get project_path(project)
      expect(response.body).to include("Reactivate")
    end

    it "does not show cancel for cancelled projects" do
      project.update!(subscription_status: "cancelled")
      get project_path(project)
      expect(response.body).not_to include("Cancel Subscription")
    end
  end
end