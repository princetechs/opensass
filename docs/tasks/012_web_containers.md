# Task 012: Web UI - Containers Controller

## Objective
Create ContainersController for start/stop/restart actions.

## Prerequisites
- Task 011 completed

## Steps

### 1. Create controller (`app/controllers/containers_controller.rb`)
```ruby
class ContainersController < ApplicationController
  before_action :authenticate_user!
  before_action :set_project
  before_action :set_container

  def show
    respond_to do |format|
      format.html
      format.json { render json: container_json }
    end
  end

  def start
    result = Containers::Launcher.call(container: @container)
    handle_result(result, 'Container starting...')
  end

  def stop
    result = Containers::Stopper.call(container: @container)
    handle_result(result, 'Container stopped.')
  end

  def restart
    result = Containers::Launcher.call(container: @container, restart: true)
    handle_result(result, 'Container restarting...')
  end

  def logs
    @logs = Docker::Client.instance.logs(@container.docker_id, tail: params[:lines] || 100)
    respond_to do |format|
      format.html
      format.json { render json: { logs: @logs } }
    end
  end

  private

  def set_project
    @project = current_tenant.projects.find(params[:project_id])
  end

  def set_container
    @container = @project.container
    redirect_to @project, alert: 'No container' unless @container
  end

  def handle_result(result, success_msg)
    respond_to do |format|
      if result.success?
        format.html { redirect_to @project, notice: success_msg }
        format.json { render json: container_json }
        format.turbo_stream
      else
        format.html { redirect_to @project, alert: result.errors.join(', ') }
        format.json { render json: { errors: result.errors }, status: :unprocessable_entity }
      end
    end
  end

  def container_json
    {
      id: @container.id,
      status: @container.status,
      health_status: @container.health_status,
      host_port: @container.host_port
    }
  end

  def current_tenant
    current_user.current_tenant
  end
end
```

### 2. Add routes
```ruby
resources :projects do
  resource :container, only: [:show] do
    post :start
    post :stop
    post :restart
    get :logs
  end
end
```

## Test Cases (`spec/tasks/task_012_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 012: Containers Controller', type: :request do
  let(:user) { create(:user) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant) }
  let(:project) { create(:project, tenant: tenant, created_by: user) }
  let!(:container) { create(:container, project: project) }

  before do
    sign_in user
    allow_any_instance_of(ApplicationController).to receive(:current_tenant).and_return(tenant)
    client = instance_double(Docker::Client)
    allow(Docker::Client).to receive(:instance).and_return(client)
    allow(client).to receive(:start).and_return(true)
    allow(client).to receive(:stop).and_return(true)
    allow(client).to receive(:logs).and_return("logs output")
  end

  describe 'GET /projects/:project_id/container' do
    it 'returns success' do
      get project_container_path(project)
      expect(response).to have_http_status(:success)
    end
  end

  describe 'POST /projects/:project_id/container/start' do
    it 'starts container' do
      post start_project_container_path(project)
      expect(response).to redirect_to(project)
      expect(container.reload.running?).to be true
    end

    it 'returns JSON' do
      post start_project_container_path(project), as: :json
      expect(response).to have_http_status(:success)
      expect(JSON.parse(response.body)['status']).to eq('running')
    end
  end

  describe 'POST /projects/:project_id/container/stop' do
    before { container.update!(status: 'running') }

    it 'stops container' do
      post stop_project_container_path(project)
      expect(response).to redirect_to(project)
      expect(container.reload.stopped?).to be true
    end
  end

  describe 'POST /projects/:project_id/container/restart' do
    before { container.update!(status: 'running') }

    it 'restarts container' do
      post restart_project_container_path(project)
      expect(response).to redirect_to(project)
    end
  end

  describe 'GET /projects/:project_id/container/logs' do
    it 'returns logs' do
      get logs_project_container_path(project), as: :json
      expect(response).to have_http_status(:success)
      expect(JSON.parse(response.body)['logs']).to be_present
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_012_spec.rb
```
✅ All tests pass
