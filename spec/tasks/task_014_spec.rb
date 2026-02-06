# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 014: API Containers", type: :task do
  describe "Api::V1::ContainersController" do
    it "exists" do
      expect(defined?(Api::V1::ContainersController)).to eq("constant")
    end
  end

  describe "API Request specs", type: :request do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
    let(:api_token) { ApiToken.generate(user: user, tenant: tenant, name: "Test Token")[1] }
    let(:headers) { { "Authorization" => "Bearer #{api_token}" } }
    let(:project) { create(:project, tenant: tenant, created_by: user) }
    let(:container) { create(:container, project: project) }
    let(:client) { mock_docker_client }

    before do
      stub_container_lifecycle(client)
      stub_container_status(client)
      stub_container_logs(client, logs: "container logs")
    end

    describe "GET /api/v1/projects/:project_id/containers/:id" do
      it "returns container details" do
        get "/api/v1/projects/#{project.id}/containers/#{container.id}", headers: headers

        expect(response).to be_successful
        body = JSON.parse(response.body)
        expect(body["status"]).to eq(container.status)
      end

      it "returns 404 for project without container" do
        container.destroy

        get "/api/v1/projects/#{project.id}/containers/1", headers: headers

        expect(response).to have_http_status(:not_found)
      end
    end

    describe "POST /api/v1/projects/:project_id/containers/:id/start" do
      it "starts container" do
        post "/api/v1/projects/#{project.id}/containers/#{container.id}/start", headers: headers

        expect(response).to be_successful
        expect(container.reload.running?).to be true
      end
    end

    describe "POST /api/v1/projects/:project_id/containers/:id/stop" do
      it "stops container" do
        container.update!(status: "running", started_at: 1.hour.ago)

        post "/api/v1/projects/#{project.id}/containers/#{container.id}/stop", headers: headers

        expect(response).to be_successful
        expect(container.reload.stopped?).to be true
      end
    end

    describe "POST /api/v1/projects/:project_id/containers/:id/restart" do
      it "restarts container" do
        container.update!(status: "running", started_at: 1.hour.ago)

        post "/api/v1/projects/#{project.id}/containers/#{container.id}/restart", headers: headers

        expect(response).to be_successful
      end
    end

    describe "GET /api/v1/projects/:project_id/containers/:id/logs" do
      it "returns container logs" do
        container.update!(status: "running", started_at: 1.hour.ago)

        get "/api/v1/projects/#{project.id}/containers/#{container.id}/logs", headers: headers

        expect(response).to be_successful
        body = JSON.parse(response.body)
        expect(body["logs"]).to eq("container logs")
      end
    end
  end
end
