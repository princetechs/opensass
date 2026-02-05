# Task 011: Web UI - Projects Controller

## Objective
Create ProjectsController with CRUD views.

## Prerequisites
- Task 004 completed

## Steps

### 1. Create controller (`app/controllers/projects_controller.rb`)
```ruby
class ProjectsController < ApplicationController
  before_action :authenticate_user!
  before_action :set_project, only: [:show, :edit, :update, :destroy]

  def index
    @projects = current_tenant.projects.includes(:container).order(created_at: :desc)
  end

  def show
    @container = @project.container
    @llm_configs = @project.llm_configs
  end

  def new
    @project = current_tenant.projects.build
  end

  def create
    @project = current_tenant.projects.build(project_params)
    @project.created_by = current_user

    if @project.save
      ContainerProvisionJob.perform_later(@project.id)
      redirect_to @project, notice: 'Project created. Container provisioning...'
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit; end

  def update
    if @project.update(project_params)
      redirect_to @project, notice: 'Project updated.'
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    Containers::Destroyer.call(container: @project.container) if @project.container
    @project.destroy
    redirect_to projects_path, notice: 'Project deleted.'
  end

  private

  def set_project
    @project = current_tenant.projects.find(params[:id])
  end

  def project_params
    params.require(:project).permit(:name, :description)
  end

  def current_tenant
    @current_tenant ||= current_user.current_tenant
  end
  helper_method :current_tenant
end
```

### 2. Create ContainerProvisionJob (`app/jobs/container_provision_job.rb`)
```ruby
class ContainerProvisionJob < ApplicationJob
  queue_as :default

  def perform(project_id, auto_start: true)
    project = Project.find(project_id)
    result = Containers::Provisioner.call(project: project)

    if result.success? && auto_start
      Containers::Launcher.call(container: result.data)
    end
  end
end
```

### 3. Add routes (`config/routes.rb`)
```ruby
Rails.application.routes.draw do
  devise_for :users
  root 'projects#index'
  resources :projects
end
```

### 4. Create basic views
- `app/views/projects/index.html.erb`
- `app/views/projects/show.html.erb`
- `app/views/projects/_form.html.erb`
- `app/views/projects/new.html.erb`
- `app/views/projects/edit.html.erb`

## Test Cases (`spec/tasks/task_011_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 011: Projects Controller', type: :request do
  let(:user) { create(:user) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant) }

  before do
    sign_in user
    allow_any_instance_of(ApplicationController).to receive(:current_tenant).and_return(tenant)
  end

  describe 'GET /projects' do
    it 'returns success' do
      get projects_path
      expect(response).to have_http_status(:success)
    end

    it 'lists projects' do
      project = create(:project, tenant: tenant, created_by: user)
      get projects_path
      expect(response.body).to include(project.name)
    end
  end

  describe 'GET /projects/:id' do
    let(:project) { create(:project, tenant: tenant, created_by: user) }

    it 'returns success' do
      get project_path(project)
      expect(response).to have_http_status(:success)
    end
  end

  describe 'POST /projects' do
    let(:valid_params) { { project: { name: 'Test Project', description: 'Desc' } } }

    it 'creates project' do
      expect {
        post projects_path, params: valid_params
      }.to change(Project, :count).by(1)
    end

    it 'enqueues provision job' do
      expect {
        post projects_path, params: valid_params
      }.to have_enqueued_job(ContainerProvisionJob)
    end

    it 'redirects to project' do
      post projects_path, params: valid_params
      expect(response).to redirect_to(Project.last)
    end
  end

  describe 'PATCH /projects/:id' do
    let(:project) { create(:project, tenant: tenant, created_by: user) }

    it 'updates project' do
      patch project_path(project), params: { project: { name: 'New Name' } }
      expect(project.reload.name).to eq('New Name')
    end
  end

  describe 'DELETE /projects/:id' do
    let!(:project) { create(:project, tenant: tenant, created_by: user) }

    it 'deletes project' do
      expect {
        delete project_path(project)
      }.to change(Project, :count).by(-1)
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_011_spec.rb
```
✅ All tests pass
