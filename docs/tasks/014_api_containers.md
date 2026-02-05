# Task 014: API - Containers Controller

## Objective
Create API endpoints for container lifecycle operations.

## Prerequisites
- Task 013 completed

## Steps

### 1. Create controller (`app/controllers/api/v1/containers_controller.rb`)
```ruby
module Api
  module V1
    class ContainersController < BaseController
      before_action :set_project
      before_action :set_container

      def show
        render_success(container_json)
      end

      def start
        result = Containers::Launcher.call(container: @container)
        handle_result(result)
      end

      def stop
        result = Containers::Stopper.call(container: @container)
        handle_result(result)
      end

      def restart
        result = Containers::Launcher.call(container: @container, restart: true)
        handle_result(result)
      end

      def logs
        lines = (params[:lines] || 100).to_i.clamp(1, 1000)
        logs = Docker::Client.instance.logs(@container.docker_id, tail: lines)
        render_success({ logs: logs, lines: lines })
      end

      def stats
        status = Docker::Client.instance.status(@container.docker_id)
        render_success({ status: status })
      end

      private

      def set_project
        @project = current_tenant.projects.find(params[:project_id])
      rescue ActiveRecord::RecordNotFound
        render json: { error: 'Project not found' }, status: :not_found
      end

      def set_container
        @container = @project.container
        render json: { error: 'No container' }, status: :not_found unless @container
      end

      def handle_result(result)
        if result.success?
          @container.reload
          render_success(container_json)
        else
          render_error(result.errors)
        end
      end

      def container_json
        {
          id: @container.id,
          docker_id: @container.docker_id,
          status: @container.status,
          health_status: @container.health_status,
          host_port: @container.host_port,
          started_at: @container.started_at&.iso8601,
          webchat_url: @project.webchat_url
        }
      end
    end
  end
end
```

### 2. Add routes
```ruby
namespace :api do
  namespace :v1 do
    resources :projects do
      resource :container, only: [:show] do
        post :start
        post :stop
        post :restart
        get :logs
        get :stats
      end
    end
  end
end
```

## Test Cases (`spec/tasks/task_014_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 014: API Containers', type: :request do
  let(:user) { create(:user) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant) }
  let(:token) { ApiToken.generate(user: user, tenant: tenant, name: 'Test').last }
  let(:headers) { { 'Authorization' => "Bearer #{token}" } }
  let(:project) { create(:project, tenant: tenant, created_by: user) }
  let!(:container) { create(:container, project: project) }

  before do
    client = instance_double(Docker::Client)
    allow(Docker::Client).to receive(:instance).and_return(client)
    allow(client).to receive(:start).and_return(true)
    allow(client).to receive(:stop).and_return(true)
    allow(client).to receive(:logs).and_return("container logs")
    allow(client).to receive(:status).and_return({ running: true })
  end

  describe 'GET /api/v1/projects/:id/container' do
    it 'returns container details' do
      get "/api/v1/projects/#{project.id}/container", headers: headers
      json = JSON.parse(response.body)
      expect(json['success']).to be true
      expect(json['data']['status']).to eq('created')
    end
  end

  describe 'POST /api/v1/projects/:id/container/start' do
    it 'starts container' do
      post "/api/v1/projects/#{project.id}/container/start", headers: headers
      json = JSON.parse(response.body)
      expect(json['success']).to be true
      expect(container.reload.running?).to be true
    end
  end

  describe 'POST /api/v1/projects/:id/container/stop' do
    before { container.update!(status: 'running') }

    it 'stops container' do
      post "/api/v1/projects/#{project.id}/container/stop", headers: headers
      json = JSON.parse(response.body)
      expect(json['success']).to be true
      expect(container.reload.stopped?).to be true
    end
  end

  describe 'POST /api/v1/projects/:id/container/restart' do
    before { container.update!(status: 'running') }

    it 'restarts container' do
      post "/api/v1/projects/#{project.id}/container/restart", headers: headers
      expect(response).to have_http_status(:success)
    end
  end

  describe 'GET /api/v1/projects/:id/container/logs' do
    it 'returns logs' do
      get "/api/v1/projects/#{project.id}/container/logs", headers: headers
      json = JSON.parse(response.body)
      expect(json['data']['logs']).to eq('container logs')
    end

    it 'accepts lines parameter' do
      get "/api/v1/projects/#{project.id}/container/logs?lines=50", headers: headers
      json = JSON.parse(response.body)
      expect(json['data']['lines']).to eq(50)
    end
  end

  describe 'GET /api/v1/projects/:id/container/stats' do
    it 'returns stats' do
      get "/api/v1/projects/#{project.id}/container/stats", headers: headers
      json = JSON.parse(response.body)
      expect(json['data']['status']).to be_present
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_014_spec.rb
```
✅ All tests pass
