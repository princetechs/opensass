# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 018: Integration Tests", type: :request do
  let(:user) { create(:user) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
  let(:client) { mock_docker_client }

  before do
    stub_container_lifecycle(client)
    stub_container_create(client)
    stub_image_operations(client)
    stub_container_status(client)
    stub_container_logs(client)
    
    sign_in user
    user.current_tenant = tenant
  end

  describe "Project Lifecycle" do
    it "allows user to create, view, and manage a project" do
      # 1. Create Project
      get new_project_path
      expect(response).to be_successful

      expect {
        post projects_path, params: { project: { name: "Integration Project", description: "Testing flow" } }
      }.to change(Project, :count).by(1)

      project = Project.last
      expect(response).to redirect_to(project_path(project))
      follow_redirect!
      
      expect(response.body).to include("Integration Project")
      
      # 2. Check Container Provisioning
      # Simulate payment completion, then execute the job manually since we are in test env
      project.mark_paid! if project.may_mark_paid?
      ContainerProvisionJob.perform_now(project.id)
      project.reload
      
      expect(project.container).to be_present
      expect(project.container.running?).to be true # Auto-start default
      
      # 3. View Container Details
      get project_container_path(project, project.container)
      expect(response).to be_successful
      expect(response.body).to include(project.container.docker_id)
      
      # 4. Restart Container via Web UI
      post restart_project_container_path(project, project.container)
      follow_redirect!
      
      expect(response.body).to include("Container restarted")
      project.reload
      expect(project.container.running?).to be true
      
      # 5. Add LLM Config
      get new_project_llm_config_path(project)
      expect(response).to be_successful
      
      expect {
        post project_llm_configs_path(project), params: { 
          llm_config: { provider: "openai", llm_model: "gpt-4o", api_key: "sk-test", is_primary: true, enabled: true } 
        }
      }.to change(LlmConfig, :count).by(1)
      
      follow_redirect!
      expect(response.body).to include("LLM configuration created") # Adjusted flash message
      
      # 6. Stop Container
      post stop_project_container_path(project, project.container)
      follow_redirect!
      expect(response.body).to include("Container stopped")
      project.reload
      expect(project.container.stopped?).to be true
      
      # 7. Delete Project
      expect {
        delete project_path(project)
      }.to change(Project, :count).by(-1)
    end
  end

  describe "API Access" do
    let(:api_token) { ApiToken.generate(user: user, tenant: tenant, name: "Integration Token")[1] }
    let(:headers) { { "Authorization" => "Bearer #{api_token}" } }

    it "allows API access with token" do
      # 1. List Projects (empty)
      get "/api/v1/projects", headers: headers
      expect(response).to be_successful
      expect(JSON.parse(response.body)).to be_empty

      # 2. Create Project via API
      expect {
        post "/api/v1/projects", params: { project: { name: "API Project" } }, headers: headers
      }.to change(Project, :count).by(1)
      
      expect(response).to have_http_status(:created)
      project_id = JSON.parse(response.body)["id"]
      
      # 3. Get Project Details
      get "/api/v1/projects/#{project_id}", headers: headers
      expect(response).to be_successful
      expect(JSON.parse(response.body)["name"]).to eq("API Project")
    end
  end
end
