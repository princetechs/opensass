# frozen_string_literal: true

require "rails_helper"

RSpec.describe PairingsController, type: :request do
  let(:user) { create(:user, :active_subscriber) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
  let(:project) { create(:project, tenant: tenant, status: "running", created_by: user) }
  let!(:container) { create(:container, :running, project: project) }

  let(:mock_manager) { instance_double(Containers::PairingManager) }

  before do
    login_as user, scope: :user
    allow(Containers::PairingManager).to receive(:new).and_return(mock_manager)
  end

  describe "GET /projects/:project_id/pairings" do
    before do
      allow(mock_manager).to receive(:list_pending).and_return([
        { "senderId" => "111", "displayName" => "Alice", "timestamp" => "2026-02-14T21:00:00Z" }
      ])
      allow(mock_manager).to receive(:list_approved).and_return(["222"])
    end

    it "shows pending pairings" do
      get project_pairings_path(project)
      expect(response.body).to include("Alice")
      expect(response.body).to include("111")
    end

    it "shows approved users" do
      get project_pairings_path(project)
      expect(response.body).to include("222")
    end

    it "shows pending count" do
      get project_pairings_path(project)
      expect(response.body).to include("Pending Requests")
    end

    it "returns 200" do
      get project_pairings_path(project)
      expect(response.status).to eq(200)
    end
  end

  describe "POST /projects/:project_id/pairings/:id/approve" do
    it "approves a pairing" do
      expect(mock_manager).to receive(:approve).with("111").and_return(true)
      post approve_project_pairing_path(project, "111")
      expect(response).to redirect_to(project_pairings_path(project))
      expect(flash[:notice]).to include("approved")
    end

    it "handles approval failure" do
      expect(mock_manager).to receive(:approve).with("111").and_return(false)
      post approve_project_pairing_path(project, "111")
      expect(flash[:alert]).to include("Failed")
    end
  end

  describe "DELETE /projects/:project_id/pairings/:id/revoke" do
    it "revokes a pairing" do
      expect(mock_manager).to receive(:revoke).with("222").and_return(true)
      delete revoke_project_pairing_path(project, "222")
      expect(response).to redirect_to(project_pairings_path(project))
      expect(flash[:notice]).to include("revoked")
    end

    it "handles revocation failure" do
      expect(mock_manager).to receive(:revoke).with("222").and_return(false)
      delete revoke_project_pairing_path(project, "222")
      expect(flash[:alert]).to include("Failed")
    end
  end

  describe "without container" do
    it "redirects to project when no container exists" do
      container.destroy
      allow(Containers::PairingManager).to receive(:new).and_call_original

      get project_pairings_path(project)
      expect(response).to redirect_to(project_path(project))
      expect(flash[:alert]).to include("No container")
    end
  end
end
