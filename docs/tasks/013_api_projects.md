# Task 013: API - Base Controller & Projects

## Objective
Create API base controller with token auth and projects endpoint.

## Prerequisites
- Task 006 completed (ApiToken model)

## Steps

### 1. Create API base (`app/controllers/api/v1/base_controller.rb`)
```ruby
module Api
  module V1
    class BaseController < ActionController::API
      before_action :authenticate_token!

      protected

      attr_reader :current_user, :current_token, :current_tenant

      private

      def authenticate_token!
        token = request.headers['Authorization']&.split(' ')&.last
        @current_token = ApiToken.find_by_token(token)

        unless @current_token&.valid_for_use?
          render json: { error: 'Unauthorized' }, status: :unauthorized
          return
        end

        @current_token.touch(:last_used_at)
        @current_user = @current_token.user
        @current_tenant = @current_token.tenant
      end

      def render_success(data, status: :ok)
        render json: { success: true, data: data }, status: status
      end

      def render_error(errors, status: :unprocessable_entity)
        render json: { success: false, errors: Array(errors) }, status: status
      end
    end
  end
end
```

### 2. Create Projects API (`app/controllers/api/v1/projects_controller.rb`)
```ruby
module Api
  module V1
    class ProjectsController < BaseController
      before_action :set_project, only: [:show, :update, :destroy]

      def index
        projects = current_tenant.projects.includes(:container)
        render_success(projects.map { |p| project_json(p) })
      end

      def show
        render_success(project_json(@project, details: true))
      end

      def create
        project = current_tenant.projects.build(project_params)
        project.created_by = current_user

        if project.save
          ContainerProvisionJob.perform_later(project.id)
          render_success(project_json(project), status: :created)
        else
          render_error(project.errors.full_messages)
        end
      end

      def update
        if @project.update(project_params)
          render_success(project_json(@project))
        else
          render_error(@project.errors.full_messages)
        end
      end

      def destroy
        Containers::Destroyer.call(container: @project.container) if @project.container
        @project.destroy
        render_success({ deleted: true })
      end

      private

      def set_project
        @project = current_tenant.projects.find(params[:id])
      rescue ActiveRecord::RecordNotFound
        render json: { error: 'Not found' }, status: :not_found
      end

      def project_params
        params.require(:project).permit(:name, :description)
      end

      def project_json(project, details: false)
        json = {
          id: project.id,
          name: project.name,
          description: project.description,
          status: project.status,
          created_at: project.created_at.iso8601
        }
        if details && project.container
          json[:container] = {
            status: project.container.status,
            host_port: project.container.host_port
          }
        end
        json
      end
    end
  end
end
```

### 3. Add routes
```ruby
namespace :api do
  namespace :v1 do
    resources :projects, only: [:index, :show, :create, :update, :destroy]
  end
end
```

## Test Cases (`spec/tasks/task_013_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 013: API Projects', type: :request do
  let(:user) { create(:user) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant) }
  let(:api_token) { ApiToken.generate(user: user, tenant: tenant, name: 'Test').first }
  let(:token) { ApiToken.generate(user: user, tenant: tenant, name: 'Test').last }
  let(:headers) { { 'Authorization' => "Bearer #{token}" } }

  describe 'authentication' do
    it 'rejects missing token' do
      get '/api/v1/projects'
      expect(response).to have_http_status(:unauthorized)
    end

    it 'rejects invalid token' do
      get '/api/v1/projects', headers: { 'Authorization' => 'Bearer invalid' }
      expect(response).to have_http_status(:unauthorized)
    end

    it 'accepts valid token' do
      get '/api/v1/projects', headers: headers
      expect(response).to have_http_status(:success)
    end
  end

  describe 'GET /api/v1/projects' do
    it 'returns projects' do
      create(:project, tenant: tenant, created_by: user, name: 'Test')
      get '/api/v1/projects', headers: headers
      
      json = JSON.parse(response.body)
      expect(json['success']).to be true
      expect(json['data'].first['name']).to eq('Test')
    end
  end

  describe 'POST /api/v1/projects' do
    it 'creates project' do
      expect {
        post '/api/v1/projects', 
             params: { project: { name: 'API Project' } },
             headers: headers
      }.to change(Project, :count).by(1)

      expect(response).to have_http_status(:created)
    end

    it 'returns errors for invalid data' do
      post '/api/v1/projects',
           params: { project: { name: '' } },
           headers: headers

      expect(response).to have_http_status(:unprocessable_entity)
      json = JSON.parse(response.body)
      expect(json['success']).to be false
    end
  end

  describe 'GET /api/v1/projects/:id' do
    let(:project) { create(:project, tenant: tenant, created_by: user) }

    it 'returns project details' do
      get "/api/v1/projects/#{project.id}", headers: headers
      json = JSON.parse(response.body)
      expect(json['data']['id']).to eq(project.id)
    end
  end

  describe 'DELETE /api/v1/projects/:id' do
    let!(:project) { create(:project, tenant: tenant, created_by: user) }

    it 'deletes project' do
      expect {
        delete "/api/v1/projects/#{project.id}", headers: headers
      }.to change(Project, :count).by(-1)
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_013_spec.rb
```
✅ All tests pass
