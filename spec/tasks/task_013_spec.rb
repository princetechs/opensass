# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 013: API Projects", type: :task do
  describe "Api::V1::BaseController" do
    it "exists" do
      expect(defined?(Api::V1::BaseController)).to eq("constant")
    end
  end

  describe "Api::V1::ProjectsController" do
    it "exists" do
      expect(defined?(Api::V1::ProjectsController)).to eq("constant")
    end
  end

  describe "API Request specs", type: :request do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
    let(:api_token) { ApiToken.generate(user: user, tenant: tenant, name: "Test Token")[1] }
    let(:headers) { { "Authorization" => "Bearer #{api_token}" } }
    let(:client) { mock_docker_client }

    before do
      stub_container_create(client)
      stub_container_lifecycle(client)
      stub_image_operations(client)
    end

    describe "GET /api/v1/projects" do
      it "returns projects" do
        create(:project, tenant: tenant, created_by: user, name: "Project 1")
        create(:project, tenant: tenant, created_by: user, name: "Project 2")

        get "/api/v1/projects", headers: headers

        expect(response).to be_successful
        expect(JSON.parse(response.body).length).to eq(2)
      end

      it "requires authentication" do
        get "/api/v1/projects"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    describe "GET /api/v1/projects/:id" do
      let(:project) { create(:project, tenant: tenant, created_by: user) }

      it "returns project details" do
        get "/api/v1/projects/#{project.id}", headers: headers

        expect(response).to be_successful
        body = JSON.parse(response.body)
        expect(body["id"]).to eq(project.id)
        expect(body["name"]).to eq(project.name)
      end

      it "returns 404 for unknown project" do
        get "/api/v1/projects/999999", headers: headers

        expect(response).to have_http_status(:not_found)
      end
    end

    describe "POST /api/v1/projects" do
      it "creates project" do
        expect {
          post "/api/v1/projects", params: { project: { name: "API Project" } }, headers: headers
        }.to change(Project, :count).by(1)

        expect(response).to have_http_status(:created)
      end

      it "returns errors for invalid project" do
        post "/api/v1/projects", params: { project: { name: "" } }, headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    describe "PATCH /api/v1/projects/:id" do
      let(:project) { create(:project, tenant: tenant, created_by: user) }

      it "updates project" do
        patch "/api/v1/projects/#{project.id}", params: { project: { name: "Updated" } }, headers: headers

        expect(response).to be_successful
        expect(project.reload.name).to eq("Updated")
      end
    end

    describe "DELETE /api/v1/projects/:id" do
      let!(:project) { create(:project, tenant: tenant, created_by: user) }

      it "deletes project" do
        expect {
          delete "/api/v1/projects/#{project.id}", headers: headers
        }.to change(Project, :count).by(-1)

        expect(response).to have_http_status(:no_content)
      end
    end

    describe "Token validation" do
      it "rejects expired tokens" do
        expired_token = create(:api_token, :expired, user: user, tenant: tenant)
        raw_token = SecureRandom.hex(32)
        expired_token.update!(token_digest: Digest::SHA256.hexdigest(raw_token))
        
        get "/api/v1/projects", headers: { "Authorization" => "Bearer #{raw_token}" }

        expect(response).to have_http_status(:unauthorized)
      end

      it "rejects revoked tokens" do
        revoked_api_token, raw_token = ApiToken.generate(user: user, tenant: tenant, name: "Revoked")
        revoked_api_token.revoke!

        get "/api/v1/projects", headers: { "Authorization" => "Bearer #{raw_token}" }

        expect(response).to have_http_status(:unauthorized)
      end
    end
  end
end
