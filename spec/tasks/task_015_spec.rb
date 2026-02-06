# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 015: API LLM Configs", type: :task do
  describe "Api::V1::LlmConfigsController" do
    it "exists" do
      expect(defined?(Api::V1::LlmConfigsController)).to eq("constant")
    end
  end

  describe "LlmConfigsController" do
    it "exists" do
      expect(defined?(LlmConfigsController)).to eq("constant")
    end
  end

  describe "API Request specs", type: :request do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
    let(:api_token) { ApiToken.generate(user: user, tenant: tenant, name: "Test Token")[1] }
    let(:headers) { { "Authorization" => "Bearer #{api_token}" } }
    let(:project) { create(:project, tenant: tenant, created_by: user) }

    describe "GET /api/v1/projects/:project_id/llm_configs" do
      it "returns llm configs" do
        create(:llm_config, project: project, provider: "openai")
        create(:llm_config, project: project, provider: "anthropic", llm_model: "claude-3")

        get "/api/v1/projects/#{project.id}/llm_configs", headers: headers

        expect(response).to be_successful
        body = JSON.parse(response.body)
        expect(body.length).to eq(2)
      end
    end

    describe "POST /api/v1/projects/:project_id/llm_configs" do
      it "creates llm config" do
        expect {
          post "/api/v1/projects/#{project.id}/llm_configs",
               params: { llm_config: { provider: "openai", llm_model: "gpt-4o", api_key: "sk-test" } },
               headers: headers
        }.to change(LlmConfig, :count).by(1)

        expect(response).to have_http_status(:created)
      end

      it "returns errors for invalid config" do
        post "/api/v1/projects/#{project.id}/llm_configs",
             params: { llm_config: { provider: "invalid" } },
             headers: headers

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    describe "PATCH /api/v1/projects/:project_id/llm_configs/:id" do
      let(:config) { create(:llm_config, project: project) }

      it "updates llm config" do
        patch "/api/v1/projects/#{project.id}/llm_configs/#{config.id}",
              params: { llm_config: { is_primary: true } },
              headers: headers

        expect(response).to be_successful
        expect(config.reload.is_primary?).to be true
      end
    end

    describe "DELETE /api/v1/projects/:project_id/llm_configs/:id" do
      let!(:config) { create(:llm_config, project: project) }

      it "deletes llm config" do
        expect {
          delete "/api/v1/projects/#{project.id}/llm_configs/#{config.id}", headers: headers
        }.to change(LlmConfig, :count).by(-1)

        expect(response).to have_http_status(:no_content)
      end
    end
  end
end
