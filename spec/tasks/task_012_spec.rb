# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 012: Web Containers Controller", type: :task do
  describe "ContainersController" do
    it "exists" do
      expect(defined?(ContainersController)).to eq("constant")
    end
  end

  describe "Request specs", type: :request do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
    let(:project) { create(:project, tenant: tenant, created_by: user) }
    let(:container) { create(:container, project: project, status: "created") }
    let(:client) { mock_docker_client }

    before do
      sign_in user
      user.current_tenant = tenant
      stub_container_lifecycle(client)
      stub_container_status(client)
      stub_container_logs(client)
    end

    describe "GET /projects/:project_id/containers/:id" do
      it "returns successful response" do
        get project_container_path(project, container)

        expect(response).to be_successful
      end
    end

    describe "POST /projects/:project_id/containers/:id/start" do
      it "starts the container" do
        post start_project_container_path(project, container)

        expect(response).to redirect_to(project_path(project))
        expect(container.reload.running?).to be true
      end
    end

    describe "POST /projects/:project_id/containers/:id/stop" do
      it "stops the container" do
        container.update!(status: "running", started_at: 1.hour.ago)
        
        post stop_project_container_path(project, container)

        expect(response).to redirect_to(project_path(project))
        expect(container.reload.stopped?).to be true
      end

      it "returns error for non-running container" do
        post stop_project_container_path(project, container)

        expect(response).to redirect_to(project_path(project))
        expect(flash[:alert]).to include("not running")
      end
    end

    describe "POST /projects/:project_id/containers/:id/restart" do
      it "restarts the container" do
        container.update!(status: "running", started_at: 1.hour.ago)
        
        post restart_project_container_path(project, container)

        expect(response).to redirect_to(project_path(project))
      end
    end
  end
end
