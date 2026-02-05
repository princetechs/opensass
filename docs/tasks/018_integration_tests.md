# Task 018: Integration Tests

## Objective
Create end-to-end integration tests for core workflows.

## Prerequisites
- Tasks 001-017 completed

## Steps

### 1. Create integration test helpers (`spec/support/integration_helpers.rb`)
```ruby
module IntegrationHelpers
  def create_user_with_tenant
    user = create(:user)
    tenant = create(:tenant)
    create(:membership, :owner, user: user, tenant: tenant)
    user.reload
    [user, tenant]
  end

  def api_headers(user, tenant)
    _, token = ApiToken.generate(user: user, tenant: tenant, name: 'Test')
    { 'Authorization' => "Bearer #{token}", 'Content-Type' => 'application/json' }
  end

  def mock_docker_for_integration
    client = instance_double(Docker::Client)
    allow(Docker::Client).to receive(:instance).and_return(client)
    
    container = double('Container', id: SecureRandom.hex(32))
    allow(client).to receive(:create_container).and_return(container)
    allow(client).to receive(:start).and_return(true)
    allow(client).to receive(:stop).and_return(true)
    allow(client).to receive(:remove).and_return(true)
    allow(client).to receive(:logs).and_return("log output")
    allow(client).to receive(:status).and_return({ running: true })
    
    client
  end
end

RSpec.configure do |config|
  config.include IntegrationHelpers, type: :integration
end
```

## Test Cases (`spec/tasks/task_018_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 018: Integration Tests', type: :integration do
  before { mock_docker_for_integration }

  describe 'Complete project lifecycle via API' do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, :owner, user: user, tenant: tenant) }
    let(:headers) { api_headers(user, tenant) }

    it 'creates project, provisions, starts, stops, and deletes' do
      # 1. Create project
      post '/api/v1/projects',
           params: { project: { name: 'Integration Test' } }.to_json,
           headers: headers

      expect(response).to have_http_status(:created)
      project_id = JSON.parse(response.body)['data']['id']

      # 2. Check project was created
      project = Project.find(project_id)
      expect(project.name).to eq('Integration Test')

      # 3. Provision container (simulate job)
      perform_enqueued_jobs
      project.reload
      expect(project.container).to be_present

      # 4. Check container status
      get "/api/v1/projects/#{project_id}/container", headers: headers
      expect(response).to have_http_status(:success)
      json = JSON.parse(response.body)
      expect(json['data']['status']).to eq('running')

      # 5. Stop container
      project.container.update!(status: 'running')
      post "/api/v1/projects/#{project_id}/container/stop", headers: headers
      expect(response).to have_http_status(:success)
      expect(project.container.reload.stopped?).to be true

      # 6. Delete project
      delete "/api/v1/projects/#{project_id}", headers: headers
      expect(response).to have_http_status(:success)
      expect(Project.exists?(project_id)).to be false
    end
  end

  describe 'LLM config management via API' do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, user: user, tenant: tenant) }
    let(:project) { create(:project, tenant: tenant, created_by: user) }
    let(:headers) { api_headers(user, tenant) }

    it 'manages LLM configurations' do
      # 1. Add OpenAI config
      post "/api/v1/projects/#{project.id}/llm_configs",
           params: { llm_config: { provider: 'openai', api_key: 'sk-test', model_name: 'gpt-4o' } }.to_json,
           headers: headers

      expect(response).to have_http_status(:created)
      config_id = JSON.parse(response.body)['data']['id']

      # 2. Verify config exists
      get "/api/v1/projects/#{project.id}/llm_configs", headers: headers
      json = JSON.parse(response.body)
      expect(json['data'].length).to eq(1)

      # 3. Update config
      patch "/api/v1/projects/#{project.id}/llm_configs/#{config_id}",
            params: { llm_config: { model_name: 'gpt-4o-mini' } }.to_json,
            headers: headers

      expect(LlmConfig.find(config_id).model_name).to eq('gpt-4o-mini')

      # 4. Delete config
      delete "/api/v1/projects/#{project.id}/llm_configs/#{config_id}",
             headers: headers

      expect(LlmConfig.exists?(config_id)).to be false
    end
  end

  describe 'Multi-tenant isolation' do
    let(:user1) { create(:user) }
    let(:tenant1) { create(:tenant) }
    let!(:membership1) { create(:membership, user: user1, tenant: tenant1) }

    let(:user2) { create(:user) }
    let(:tenant2) { create(:tenant) }
    let!(:membership2) { create(:membership, user: user2, tenant: tenant2) }

    it 'isolates projects between tenants' do
      project1 = create(:project, tenant: tenant1, created_by: user1, name: 'Tenant1 Project')
      project2 = create(:project, tenant: tenant2, created_by: user2, name: 'Tenant2 Project')

      # User1 can only see their project
      headers1 = api_headers(user1, tenant1)
      get '/api/v1/projects', headers: headers1
      json = JSON.parse(response.body)
      expect(json['data'].map { |p| p['name'] }).to eq(['Tenant1 Project'])

      # User2 can only see their project
      headers2 = api_headers(user2, tenant2)
      get '/api/v1/projects', headers: headers2
      json = JSON.parse(response.body)
      expect(json['data'].map { |p| p['name'] }).to eq(['Tenant2 Project'])

      # User1 cannot access User2's project
      get "/api/v1/projects/#{project2.id}", headers: headers1
      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'Web UI workflow' do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, user: user, tenant: tenant) }

    before do
      sign_in user
      allow_any_instance_of(ApplicationController).to receive(:current_tenant).and_return(tenant)
    end

    it 'creates and manages project through web UI' do
      # Create project
      post projects_path, params: { project: { name: 'Web Project', description: 'Test' } }
      expect(response).to redirect_to(Project.last)

      project = Project.last
      expect(project.name).to eq('Web Project')

      # View project
      get project_path(project)
      expect(response).to have_http_status(:success)
      expect(response.body).to include('Web Project')

      # Edit project
      patch project_path(project), params: { project: { name: 'Updated Name' } }
      expect(project.reload.name).to eq('Updated Name')

      # Delete project
      delete project_path(project)
      expect(response).to redirect_to(projects_path)
      expect(Project.exists?(project.id)).to be false
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_018_spec.rb
```
✅ All tests pass
