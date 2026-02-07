# OpenClawSaaS - Implementation Plan

## 🎯 Deployment Scenario

| Aspect | Decision |
|--------|----------|
| **Environment** | Local development / AWS EC2 (single host) |
| **Container Runtime** | Docker Engine via Docker API |
| **Management Interface** | Rails Web UI + REST API |
| **Database** | PostgreSQL (production) / SQLite (development) |
| **Background Jobs** | SolidQueue (Rails 8 built-in) |

---

## 🏗️ System Architecture

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                            EC2 Instance / Local                              │
│                                                                              │
│  ┌────────────────────────────────────────────────────────────────────────┐ │
│  │                         Rails Application                               │ │
│  │                                                                         │ │
│  │  ┌─────────────────┐    ┌─────────────────┐    ┌─────────────────────┐ │ │
│  │  │   Web UI        │    │    REST API      │    │   Background Jobs   │ │ │
│  │  │   Controllers   │    │    /api/v1/*     │    │   (SolidQueue)      │ │ │
│  │  └────────┬────────┘    └────────┬────────┘    └──────────┬──────────┘ │ │
│  │           │                      │                        │            │ │
│  │           └──────────────────────┼────────────────────────┘            │ │
│  │                                  │                                      │ │
│  │                                  ▼                                      │ │
│  │                    ┌─────────────────────────┐                         │ │
│  │                    │    Service Layer         │                         │ │
│  │                    │  ContainerManager        │                         │ │
│  │                    │  ProjectProvisioner      │                         │ │
│  │                    │  HealthMonitor           │                         │ │
│  │                    └────────────┬────────────┘                         │ │
│  │                                 │                                       │ │
│  │                                 ▼                                       │ │
│  │                    ┌─────────────────────────┐                         │ │
│  │                    │    Docker API Client     │                         │ │
│  │                    │  (docker-api gem)        │                         │ │
│  │                    └────────────┬────────────┘                         │ │
│  │                                 │                                       │ │
│  └─────────────────────────────────┼───────────────────────────────────────┘ │
│                                    │                                         │
│                                    ▼                                         │
│  ┌─────────────────────────────────────────────────────────────────────────┐ │
│  │                          Docker Engine                                   │ │
│  │                     /var/run/docker.sock                                 │ │
│  │                                                                          │ │
│  │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  ┌─────────────┐  │ │
│  │  │ openclaw-    │  │ openclaw-    │  │ openclaw-    │  │   nginx     │  │ │
│  │  │ tenant-acme  │  │ tenant-foo   │  │ tenant-bar   │  │   proxy     │  │ │
│  │  │ :19001       │  │ :19002       │  │ :19003       │  │   :80/:443  │  │ │
│  │  └──────────────┘  └──────────────┘  └──────────────┘  └─────────────┘  │ │
│  │                                                                          │ │
│  └─────────────────────────────────────────────────────────────────────────┘ │
│                                                                              │
│  ┌─────────────────────────────────────────────────────────────────────────┐ │
│  │                          PostgreSQL / Redis                              │ │
│  └─────────────────────────────────────────────────────────────────────────┘ │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
```

---

## 📁 Simplified Project Structure

```
opensass/
├── app/
│   ├── controllers/
│   │   ├── application_controller.rb
│   │   ├── dashboard_controller.rb        # Main dashboard UI
│   │   ├── projects_controller.rb         # Project management UI
│   │   ├── containers_controller.rb       # Container actions UI
│   │   ├── settings_controller.rb         # User/tenant settings UI
│   │   └── api/
│   │       └── v1/
│   │           ├── base_controller.rb     # API base with auth
│   │           ├── projects_controller.rb # Project CRUD API
│   │           ├── containers_controller.rb # Container actions API
│   │           ├── configs_controller.rb  # LLM config API
│   │           └── auth_controller.rb     # Token auth API
│   │
│   ├── models/
│   │   ├── user.rb                        # Devise user
│   │   ├── tenant.rb                      # Organization
│   │   ├── membership.rb                  # User-Tenant join
│   │   ├── project.rb                     # OpenClaw project
│   │   ├── container.rb                   # Docker container record
│   │   ├── llm_config.rb                  # LLM provider settings
│   │   ├── api_token.rb                   # API authentication tokens
│   │   └── concerns/
│   │       ├── tenant_scoped.rb           # Multi-tenant concern
│   │       └── encryptable.rb             # Attribute encryption
│   │
│   ├── services/
│   │   ├── base_service.rb                # Service base class
│   │   ├── docker/
│   │   │   ├── client.rb                  # Docker API wrapper
│   │   │   ├── container_manager.rb       # Create/start/stop
│   │   │   ├── image_manager.rb           # Pull/list images
│   │   │   ├── network_manager.rb         # Network setup
│   │   │   └── volume_manager.rb          # Volume management
│   │   ├── projects/
│   │   │   ├── creator.rb                 # Full project setup
│   │   │   ├── destroyer.rb               # Full cleanup
│   │   │   └── config_generator.rb        # OpenClaw config
│   │   ├── containers/
│   │   │   ├── provisioner.rb             # Create container
│   │   │   ├── launcher.rb                # Start container
│   │   │   ├── stopper.rb                 # Stop container
│   │   │   └── health_checker.rb          # Health checks
│   │   └── auth/
│   │       ├── token_generator.rb         # API tokens
│   │       └── gateway_authenticator.rb   # OpenClaw auth
│   │
│   ├── jobs/
│   │   ├── container_health_job.rb        # Periodic health checks
│   │   ├── container_cleanup_job.rb       # Clean stopped containers
│   │   ├── usage_tracking_job.rb          # Track utilization
│   │   └── container_provision_job.rb     # Async provisioning
│   │
│   ├── views/
│   │   ├── layouts/
│   │   ├── dashboard/
│   │   ├── projects/
│   │   ├── containers/
│   │   └── settings/
│   │
│   └── javascript/
│       ├── controllers/                   # Stimulus controllers
│       │   ├── container_controller.js    # Real-time status
│       │   └── logs_controller.js         # Live logs viewer
│       └── application.js
│
├── config/
│   ├── routes.rb
│   ├── database.yml
│   ├── opensass.yml                       # App configuration
│   └── initializers/
│       ├── devise.rb
│       ├── docker.rb                      # Docker client config
│       └── opensass.rb                    # Load config
│
├── db/
│   ├── migrate/
│   └── seeds.rb
│
├── lib/
│   └── opensass/
│       ├── configuration.rb               # Config class
│       └── docker_utils.rb                # Docker helpers
│
└── docker/
    ├── nginx/
    │   └── default.conf.template          # Nginx config template
    └── docker-compose.yml                 # Local development
```

---

## 🗂️ Database Schema

### Core Tables

```ruby
# db/migrate/001_create_users.rb
class CreateUsers < ActiveRecord::Migration[8.0]
  def change
    create_table :users do |t|
      # Devise fields
      t.string :email, null: false
      t.string :encrypted_password, null: false
      t.string :reset_password_token
      t.datetime :reset_password_sent_at
      t.datetime :remember_created_at
      t.integer :sign_in_count, default: 0
      t.datetime :current_sign_in_at
      t.datetime :last_sign_in_at
      t.string :current_sign_in_ip
      t.string :last_sign_in_ip
      t.string :confirmation_token
      t.datetime :confirmed_at
      t.datetime :confirmation_sent_at
      
      # Profile
      t.string :first_name
      t.string :last_name
      t.string :avatar_url
      t.boolean :admin, default: false
      
      t.timestamps
      
      t.index :email, unique: true
      t.index :reset_password_token, unique: true
      t.index :confirmation_token, unique: true
    end
  end
end

# db/migrate/002_create_tenants.rb
class CreateTenants < ActiveRecord::Migration[8.0]
  def change
    create_table :tenants do |t|
      t.string :name, null: false
      t.string :subdomain, null: false
      t.string :plan, default: 'free'
      t.jsonb :settings, default: {}
      t.boolean :active, default: true
      t.datetime :trial_ends_at
      
      t.timestamps
      
      t.index :subdomain, unique: true
    end
  end
end

# db/migrate/003_create_memberships.rb
class CreateMemberships < ActiveRecord::Migration[8.0]
  def change
    create_table :memberships do |t|
      t.references :user, null: false, foreign_key: true
      t.references :tenant, null: false, foreign_key: true
      t.string :role, default: 'member'  # owner, admin, member
      t.datetime :accepted_at
      
      t.timestamps
      
      t.index [:user_id, :tenant_id], unique: true
    end
  end
end

# db/migrate/004_create_projects.rb
class CreateProjects < ActiveRecord::Migration[8.0]
  def change
    create_table :projects do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      
      t.string :name, null: false
      t.text :description
      t.string :status, default: 'pending'  # pending, provisioning, running, stopped, error
      t.string :gateway_token              # Encrypted OpenClaw gateway token
      t.jsonb :settings, default: {}       # OpenClaw configuration overrides
      
      t.timestamps
      
      t.index [:tenant_id, :name], unique: true
    end
  end
end

# db/migrate/005_create_containers.rb
class CreateContainers < ActiveRecord::Migration[8.0]
  def change
    create_table :containers do |t|
      t.references :project, null: false, foreign_key: true
      
      t.string :docker_id                  # Docker container ID
      t.string :docker_name                # Container name
      t.string :image, null: false         # Docker image used
      t.integer :host_port                 # Allocated host port
      t.string :status, default: 'created' # created, running, stopped, error
      t.string :health_status              # healthy, unhealthy, unknown
      
      t.datetime :started_at
      t.datetime :stopped_at
      t.datetime :last_health_check_at
      
      t.jsonb :resource_usage, default: {} # CPU, memory stats
      t.jsonb :env_vars, default: {}       # Environment variables (encrypted)
      
      t.timestamps
      
      t.index :docker_id, unique: true
      t.index :host_port, unique: true
    end
  end
end

# db/migrate/006_create_llm_configs.rb
class CreateLlmConfigs < ActiveRecord::Migration[8.0]
  def change
    create_table :llm_configs do |t|
      t.references :project, null: false, foreign_key: true
      
      t.string :provider, null: false      # openai, anthropic, openrouter, etc.
      t.string :api_key                    # Encrypted
      t.string :model_name                 # Default model
      t.boolean :is_primary, default: false
      t.boolean :enabled, default: true
      t.jsonb :settings, default: {}       # Provider-specific settings
      
      t.timestamps
      
      t.index [:project_id, :provider], unique: true
    end
  end
end

# db/migrate/007_create_api_tokens.rb
class CreateApiTokens < ActiveRecord::Migration[8.0]
  def change
    create_table :api_tokens do |t|
      t.references :user, null: false, foreign_key: true
      t.references :tenant, null: false, foreign_key: true
      
      t.string :name, null: false
      t.string :token_digest, null: false  # Hashed token
      t.string :prefix, null: false        # First 8 chars for identification
      t.text :scopes, array: true, default: []
      
      t.datetime :last_used_at
      t.datetime :expires_at
      t.datetime :revoked_at
      
      t.timestamps
      
      t.index :token_digest, unique: true
      t.index :prefix
    end
  end
end
```

---

## 🎮 Controller Design

### Web UI Controllers

```ruby
# app/controllers/application_controller.rb
class ApplicationController < ActionController::Base
  before_action :authenticate_user!
  before_action :set_current_tenant
  
  helper_method :current_tenant
  
  private
  
  def set_current_tenant
    @current_tenant = current_user&.current_tenant
    
    if @current_tenant.nil? && current_user
      # Redirect to tenant selection or creation
      redirect_to new_tenant_path unless controller_name == 'tenants'
    end
  end
  
  def current_tenant
    @current_tenant
  end
  
  def authorize_project!
    @project = current_tenant.projects.find(params[:project_id] || params[:id])
  rescue ActiveRecord::RecordNotFound
    redirect_to projects_path, alert: 'Project not found'
  end
end

# app/controllers/projects_controller.rb
class ProjectsController < ApplicationController
  before_action :authorize_project!, only: [:show, :edit, :update, :destroy]
  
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
    result = Projects::Creator.call(
      tenant: current_tenant,
      user: current_user,
      params: project_params
    )
    
    if result.success?
      redirect_to result.data, notice: 'Project created! Container is being provisioned...'
    else
      @project = current_tenant.projects.build(project_params)
      flash.now[:alert] = result.errors.join(', ')
      render :new
    end
  end
  
  def destroy
    result = Projects::Destroyer.call(project: @project)
    
    if result.success?
      redirect_to projects_path, notice: 'Project deleted'
    else
      redirect_to @project, alert: result.errors.join(', ')
    end
  end
  
  private
  
  def project_params
    params.require(:project).permit(:name, :description, settings: {})
  end
end

# app/controllers/containers_controller.rb
class ContainersController < ApplicationController
  before_action :set_project
  before_action :set_container
  
  # POST /projects/:project_id/container/start
  def start
    result = Containers::Launcher.call(container: @container)
    
    respond_to do |format|
      if result.success?
        format.html { redirect_to @project, notice: 'Container starting...' }
        format.json { render json: { status: 'starting' } }
        format.turbo_stream { render turbo_stream: turbo_stream.replace(@container) }
      else
        format.html { redirect_to @project, alert: result.errors.join(', ') }
        format.json { render json: { errors: result.errors }, status: :unprocessable_entity }
      end
    end
  end
  
  # POST /projects/:project_id/container/stop
  def stop
    result = Containers::Stopper.call(container: @container)
    
    respond_to do |format|
      if result.success?
        format.html { redirect_to @project, notice: 'Container stopped' }
        format.json { render json: { status: 'stopped' } }
        format.turbo_stream { render turbo_stream: turbo_stream.replace(@container) }
      else
        format.html { redirect_to @project, alert: result.errors.join(', ') }
        format.json { render json: { errors: result.errors }, status: :unprocessable_entity }
      end
    end
  end
  
  # POST /projects/:project_id/container/restart
  def restart
    result = Containers::Launcher.call(container: @container, restart: true)
    
    respond_to do |format|
      if result.success?
        format.html { redirect_to @project, notice: 'Container restarting...' }
        format.json { render json: { status: 'restarting' } }
      else
        format.html { redirect_to @project, alert: result.errors.join(', ') }
        format.json { render json: { errors: result.errors }, status: :unprocessable_entity }
      end
    end
  end
  
  # GET /projects/:project_id/container/logs
  def logs
    @logs = Docker::Client.instance.logs(@container.docker_id, tail: params[:lines] || 100)
    
    respond_to do |format|
      format.html
      format.json { render json: { logs: @logs } }
    end
  end
  
  # GET /projects/:project_id/container/stats
  def stats
    @stats = Docker::Client.instance.stats(@container.docker_id)
    
    respond_to do |format|
      format.json { render json: @stats }
    end
  end
  
  private
  
  def set_project
    @project = current_tenant.projects.find(params[:project_id])
  end
  
  def set_container
    @container = @project.container
    redirect_to @project, alert: 'No container found' unless @container
  end
end
```

### REST API Controllers

```ruby
# app/controllers/api/v1/base_controller.rb
module Api
  module V1
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods
      
      before_action :authenticate_api_token!
      before_action :set_tenant
      
      rescue_from ActiveRecord::RecordNotFound, with: :not_found
      rescue_from ActionController::ParameterMissing, with: :bad_request
      
      protected
      
      attr_reader :current_user, :current_token, :current_tenant
      
      private
      
      def authenticate_api_token!
        authenticate_or_request_with_http_token do |token, _options|
          @current_token = ApiToken.find_by_token(token)
          
          if @current_token&.valid_for_use?
            @current_token.touch(:last_used_at)
            @current_user = @current_token.user
            true
          else
            false
          end
        end
      end
      
      def set_tenant
        @current_tenant = @current_token&.tenant
      end
      
      def render_success(data, status: :ok, meta: {})
        render json: {
          success: true,
          data: data,
          meta: meta.merge(timestamp: Time.current.iso8601)
        }, status: status
      end
      
      def render_error(errors, status: :unprocessable_entity)
        render json: {
          success: false,
          errors: Array(errors),
          timestamp: Time.current.iso8601
        }, status: status
      end
      
      def not_found
        render_error('Resource not found', status: :not_found)
      end
      
      def bad_request(exception)
        render_error(exception.message, status: :bad_request)
      end
    end
  end
end

# app/controllers/api/v1/projects_controller.rb
module Api
  module V1
    class ProjectsController < BaseController
      before_action :set_project, only: [:show, :update, :destroy]
      
      # GET /api/v1/projects
      def index
        projects = current_tenant.projects.includes(:container)
        render_success(projects.map { |p| project_json(p) })
      end
      
      # GET /api/v1/projects/:id
      def show
        render_success(project_json(@project, include_details: true))
      end
      
      # POST /api/v1/projects
      def create
        result = Projects::Creator.call(
          tenant: current_tenant,
          user: current_user,
          params: project_params
        )
        
        if result.success?
          render_success(project_json(result.data), status: :created)
        else
          render_error(result.errors)
        end
      end
      
      # PATCH /api/v1/projects/:id
      def update
        if @project.update(project_params)
          render_success(project_json(@project))
        else
          render_error(@project.errors.full_messages)
        end
      end
      
      # DELETE /api/v1/projects/:id
      def destroy
        result = Projects::Destroyer.call(project: @project)
        
        if result.success?
          render_success({ deleted: true })
        else
          render_error(result.errors)
        end
      end
      
      private
      
      def set_project
        @project = current_tenant.projects.find(params[:id])
      end
      
      def project_params
        params.require(:project).permit(:name, :description, settings: {})
      end
      
      def project_json(project, include_details: false)
        json = {
          id: project.id,
          name: project.name,
          description: project.description,
          status: project.status,
          created_at: project.created_at.iso8601,
          updated_at: project.updated_at.iso8601
        }
        
        if include_details
          json[:container] = container_json(project.container) if project.container
          json[:llm_configs] = project.llm_configs.map { |c| llm_config_json(c) }
          json[:webchat_url] = project.webchat_url
        else
          json[:container_status] = project.container&.status
        end
        
        json
      end
      
      def container_json(container)
        return nil unless container
        
        {
          id: container.id,
          docker_id: container.docker_id,
          status: container.status,
          health_status: container.health_status,
          host_port: container.host_port,
          started_at: container.started_at&.iso8601,
          resource_usage: container.resource_usage
        }
      end
      
      def llm_config_json(config)
        {
          id: config.id,
          provider: config.provider,
          model_name: config.model_name,
          is_primary: config.is_primary,
          enabled: config.enabled
        }
      end
    end
  end
end

# app/controllers/api/v1/containers_controller.rb
module Api
  module V1
    class ContainersController < BaseController
      before_action :set_project
      before_action :set_container
      
      # GET /api/v1/projects/:project_id/container
      def show
        render_success(container_details)
      end
      
      # POST /api/v1/projects/:project_id/container/start
      def start
        result = Containers::Launcher.call(container: @container)
        handle_action_result(result, 'started')
      end
      
      # POST /api/v1/projects/:project_id/container/stop
      def stop
        result = Containers::Stopper.call(container: @container)
        handle_action_result(result, 'stopped')
      end
      
      # POST /api/v1/projects/:project_id/container/restart
      def restart
        result = Containers::Launcher.call(container: @container, restart: true)
        handle_action_result(result, 'restarted')
      end
      
      # GET /api/v1/projects/:project_id/container/logs
      def logs
        lines = (params[:lines] || 100).to_i.clamp(1, 1000)
        logs = Docker::Client.instance.logs(@container.docker_id, tail: lines)
        
        render_success({
          container_id: @container.docker_id,
          lines: lines,
          logs: logs
        })
      end
      
      # GET /api/v1/projects/:project_id/container/stats
      def stats
        stats = Docker::Client.instance.stats(@container.docker_id)
        
        render_success({
          container_id: @container.docker_id,
          stats: stats,
          timestamp: Time.current.iso8601
        })
      end
      
      private
      
      def set_project
        @project = current_tenant.projects.find(params[:project_id])
      end
      
      def set_container
        @container = @project.container
        render_error('No container provisioned', status: :not_found) unless @container
      end
      
      def handle_action_result(result, action)
        if result.success?
          @container.reload
          render_success({
            action: action,
            container: container_details
          })
        else
          render_error(result.errors)
        end
      end
      
      def container_details
        {
          id: @container.id,
          docker_id: @container.docker_id,
          docker_name: @container.docker_name,
          image: @container.image,
          status: @container.status,
          health_status: @container.health_status,
          host_port: @container.host_port,
          started_at: @container.started_at&.iso8601,
          stopped_at: @container.stopped_at&.iso8601,
          last_health_check_at: @container.last_health_check_at&.iso8601,
          resource_usage: @container.resource_usage,
          webchat_url: @project.webchat_url
        }
      end
    end
  end
end
```

---

## 🐳 Docker Service Layer

```ruby
# app/services/docker/client.rb
require 'docker-api'

module Docker
  class Client
    include Singleton
    
    def initialize
      @connection = ::Docker::Connection.new(
        ENV.fetch('DOCKER_HOST', 'unix:///var/run/docker.sock'),
        {}
      )
    end
    
    def create_container(name:, image:, env:, port:, volumes: [], labels: {})
      ::Docker::Container.create(
        {
          'name' => name,
          'Image' => image,
          'Env' => format_env(env),
          'Labels' => default_labels.merge(labels),
          'HostConfig' => {
            'PortBindings' => {
              '18789/tcp' => [{ 'HostPort' => port.to_s }]
            },
            'Binds' => volumes,
            'Memory' => memory_limit,
            'NanoCpus' => cpu_limit,
            'RestartPolicy' => { 'Name' => 'unless-stopped' }
          },
          'ExposedPorts' => {
            '18789/tcp' => {}
          }
        },
        @connection
      )
    end
    
    def start(container_id)
      container = fetch_container(container_id)
      container.start
      container.refresh!
    end
    
    def stop(container_id, timeout: 30)
      container = fetch_container(container_id)
      container.stop('timeout' => timeout)
      container.refresh!
    end
    
    def remove(container_id, force: false)
      container = fetch_container(container_id)
      container.delete(force: force, v: true)  # v: true removes volumes
      true
    end
    
    def status(container_id)
      container = fetch_container(container_id)
      state = container.info['State']
      
      {
        running: state['Running'],
        status: state['Status'],
        health: state.dig('Health', 'Status'),
        started_at: state['StartedAt'],
        finished_at: state['FinishedAt']
      }
    rescue ::Docker::Error::NotFoundError
      { running: false, status: 'removed' }
    end
    
    def logs(container_id, tail: 100, since: nil)
      container = fetch_container(container_id)
      
      options = {
        stdout: true,
        stderr: true,
        tail: tail,
        timestamps: true
      }
      options[:since] = since.to_i if since
      
      container.logs(options)
    end
    
    def stats(container_id)
      container = fetch_container(container_id)
      raw_stats = container.stats(stream: false)
      
      {
        cpu_percent: calculate_cpu_percent(raw_stats),
        memory_usage: raw_stats.dig('memory_stats', 'usage'),
        memory_limit: raw_stats.dig('memory_stats', 'limit'),
        memory_percent: calculate_memory_percent(raw_stats),
        network_rx: raw_stats.dig('networks', 'eth0', 'rx_bytes'),
        network_tx: raw_stats.dig('networks', 'eth0', 'tx_bytes')
      }
    end
    
    def healthy?(container_id)
      status_info = status(container_id)
      status_info[:running] && status_info[:health] == 'healthy'
    end
    
    def pull_image(image_name)
      ::Docker::Image.create('fromImage' => image_name, &method(:log_progress))
    end
    
    def image_exists?(image_name)
      ::Docker::Image.exist?(image_name, {}, @connection)
    end
    
    private
    
    def fetch_container(container_id)
      ::Docker::Container.get(container_id, {}, @connection)
    end
    
    def format_env(env_hash)
      env_hash.map { |k, v| "#{k}=#{v}" }
    end
    
    def default_labels
      {
        'app' => 'opensass',
        'managed-by' => 'opensass-rails'
      }
    end
    
    def memory_limit
      ENV.fetch('CONTAINER_MEMORY_LIMIT', '1g').then do |limit|
        case limit
        when /(\d+)g/i then Regexp.last_match(1).to_i * 1024 * 1024 * 1024
        when /(\d+)m/i then Regexp.last_match(1).to_i * 1024 * 1024
        else 1024 * 1024 * 1024  # 1GB default
        end
      end
    end
    
    def cpu_limit
      (ENV.fetch('CONTAINER_CPU_LIMIT', '1.0').to_f * 1_000_000_000).to_i
    end
    
    def calculate_cpu_percent(stats)
      cpu_delta = stats.dig('cpu_stats', 'cpu_usage', 'total_usage').to_f -
                  stats.dig('precpu_stats', 'cpu_usage', 'total_usage').to_f
      system_delta = stats.dig('cpu_stats', 'system_cpu_usage').to_f -
                     stats.dig('precpu_stats', 'system_cpu_usage').to_f
      
      return 0.0 if system_delta.zero?
      
      num_cpus = stats.dig('cpu_stats', 'online_cpus') || 1
      ((cpu_delta / system_delta) * num_cpus * 100).round(2)
    end
    
    def calculate_memory_percent(stats)
      usage = stats.dig('memory_stats', 'usage').to_f
      limit = stats.dig('memory_stats', 'limit').to_f
      
      return 0.0 if limit.zero?
      
      ((usage / limit) * 100).round(2)
    end
    
    def log_progress(chunk)
      Rails.logger.debug("Docker pull: #{chunk}")
    end
  end
end

# app/services/containers/provisioner.rb
module Containers
  class Provisioner < BaseService
    def initialize(project:)
      super()
      @project = project
    end
    
    def perform
      validate_no_existing_container!
      
      port = allocate_port
      docker_name = generate_container_name
      
      # Create container in Docker
      docker_container = Docker::Client.instance.create_container(
        name: docker_name,
        image: openclaw_image,
        env: build_environment,
        port: port,
        volumes: build_volumes,
        labels: { 'project_id' => @project.id.to_s }
      )
      
      # Create database record
      container = @project.create_container!(
        docker_id: docker_container.id,
        docker_name: docker_name,
        image: openclaw_image,
        host_port: port,
        status: 'created',
        env_vars: encrypted_env_vars
      )
      
      @result = container
    end
    
    private
    
    def validate_no_existing_container!
      if @project.container.present?
        @errors << 'Project already has a container'
        raise ActiveRecord::Rollback
      end
    end
    
    def allocate_port
      port_range = ENV.fetch('PORT_RANGE_START', 19000).to_i..
                   ENV.fetch('PORT_RANGE_END', 20000).to_i
      
      used_ports = Container.where.not(host_port: nil).pluck(:host_port)
      available = port_range.to_a - used_ports
      
      if available.empty?
        @errors << 'No available ports'
        raise ActiveRecord::Rollback
      end
      
      available.sample
    end
    
    def generate_container_name
      "openclaw-#{@project.tenant.subdomain}-#{@project.id}"
    end
    
    def openclaw_image
      ENV.fetch('OPENCLAW_IMAGE', 'ghcr.io/openclaw/openclaw:latest')
    end
    
    def build_environment
      env = {
        'OPENCLAW_GATEWAY_TOKEN' => @project.gateway_token,
        'OPENCLAW_GATEWAY_HOST' => '0.0.0.0',
        'OPENCLAW_GATEWAY_PORT' => '18789'
      }
      
      # Add LLM API keys
      @project.llm_configs.enabled.each do |config|
        env_key = "#{config.provider.upcase}_API_KEY"
        env[env_key] = config.api_key
      end
      
      env
    end
    
    def build_volumes
      data_volume = "opensass-data-#{@project.id}:/home/node/.openclaw"
      [data_volume]
    end
    
    def encrypted_env_vars
      # Store non-sensitive env vars for reference
      { configured_providers: @project.llm_configs.enabled.pluck(:provider) }
    end
  end
end

# app/services/containers/launcher.rb
module Containers
  class Launcher < BaseService
    def initialize(container:, restart: false)
      super()
      @container = container
      @restart = restart
    end
    
    def perform
      if @restart
        Docker::Client.instance.stop(@container.docker_id)
      end
      
      Docker::Client.instance.start(@container.docker_id)
      
      @container.update!(
        status: 'running',
        started_at: Time.current,
        stopped_at: nil
      )
      
      # Schedule health check
      ContainerHealthJob.perform_later(@container.id)
      
      @result = @container.reload
    rescue ::Docker::Error::ServerError => e
      @errors << "Docker error: #{e.message}"
      @container.update!(status: 'error')
      raise ActiveRecord::Rollback
    end
  end
end

# app/services/containers/stopper.rb
module Containers
  class Stopper < BaseService
    def initialize(container:, timeout: 30)
      super()
      @container = container
      @timeout = timeout
    end
    
    def perform
      Docker::Client.instance.stop(@container.docker_id, timeout: @timeout)
      
      @container.update!(
        status: 'stopped',
        stopped_at: Time.current
      )
      
      @result = @container.reload
    rescue ::Docker::Error::ServerError => e
      @errors << "Docker error: #{e.message}"
      raise ActiveRecord::Rollback
    end
  end
end
```

---

## 🛣️ Routes Configuration

```ruby
# config/routes.rb
Rails.application.routes.draw do
  # Devise authentication
  devise_for :users, controllers: {
    sessions: 'users/sessions',
    registrations: 'users/registrations'
  }
  
  # Root
  root 'dashboard#index'
  
  # Dashboard
  get 'dashboard', to: 'dashboard#index'
  
  # Tenant management
  resources :tenants, only: [:new, :create, :edit, :update] do
    member do
      post :switch  # Switch active tenant
    end
    resources :invitations, only: [:new, :create, :destroy]
  end
  
  # Projects with nested container actions
  resources :projects do
    resource :container, only: [:show] do
      post :start
      post :stop
      post :restart
      get :logs
      get :stats
    end
    
    resources :llm_configs, path: 'config/llm', only: [:index, :create, :update, :destroy]
  end
  
  # Settings
  resource :settings, only: [:show, :update] do
    get :api_tokens
    post :generate_token
    delete 'revoke_token/:id', action: :revoke_token, as: :revoke_token
  end
  
  # ============================================
  # REST API - Versioned
  # ============================================
  namespace :api do
    namespace :v1 do
      # Authentication
      post 'auth/token', to: 'auth#create_token'
      delete 'auth/token', to: 'auth#revoke_token'
      get 'auth/me', to: 'auth#me'
      
      # Projects
      resources :projects, only: [:index, :show, :create, :update, :destroy] do
        # Nested container actions
        resource :container, only: [:show] do
          post :start
          post :stop
          post :restart
          get :logs
          get :stats
        end
        
        # LLM configurations
        resources :llm_configs, path: 'llm', only: [:index, :create, :update, :destroy]
      end
      
      # Direct container operations (by container ID)
      resources :containers, only: [:index, :show] do
        member do
          post :start
          post :stop
          post :restart
          get :logs
          get :stats
        end
      end
      
      # Tenant info
      resource :tenant, only: [:show, :update]
      
      # Health check
      get 'health', to: 'health#check'
    end
  end
  
  # Health check for load balancers
  get 'health', to: 'health#check'
end
```

---

## 📡 API Documentation

### Authentication

All API requests require a Bearer token:

```bash
curl -X GET https://api.example.com/api/v1/projects \
  -H "Authorization: Bearer your_api_token_here"
```

### Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| **Projects** |
| GET | `/api/v1/projects` | List all projects |
| POST | `/api/v1/projects` | Create new project |
| GET | `/api/v1/projects/:id` | Get project details |
| PATCH | `/api/v1/projects/:id` | Update project |
| DELETE | `/api/v1/projects/:id` | Delete project |
| **Containers** |
| GET | `/api/v1/projects/:id/container` | Get container status |
| POST | `/api/v1/projects/:id/container/start` | Start container |
| POST | `/api/v1/projects/:id/container/stop` | Stop container |
| POST | `/api/v1/projects/:id/container/restart` | Restart container |
| GET | `/api/v1/projects/:id/container/logs` | Get container logs |
| GET | `/api/v1/projects/:id/container/stats` | Get container stats |
| **LLM Config** |
| GET | `/api/v1/projects/:id/llm` | List LLM configs |
| POST | `/api/v1/projects/:id/llm` | Add LLM provider |
| PATCH | `/api/v1/projects/:id/llm/:config_id` | Update config |
| DELETE | `/api/v1/projects/:id/llm/:config_id` | Remove config |

### Example Requests

```bash
# Create a project
curl -X POST https://api.example.com/api/v1/projects \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "project": {
      "name": "My AI Assistant",
      "description": "Personal assistant project"
    }
  }'

# Start container
curl -X POST https://api.example.com/api/v1/projects/1/container/start \
  -H "Authorization: Bearer $TOKEN"

# Get logs
curl -X GET "https://api.example.com/api/v1/projects/1/container/logs?lines=50" \
  -H "Authorization: Bearer $TOKEN"

# Add LLM provider
curl -X POST https://api.example.com/api/v1/projects/1/llm \
  -H "Authorization: Bearer $TOKEN" \
  -H "Content-Type: application/json" \
  -d '{
    "llm_config": {
      "provider": "openai",
      "api_key": "sk-...",
      "model_name": "gpt-4o",
      "is_primary": true
    }
  }'
```

---

## 🔄 Background Jobs

```ruby
# app/jobs/container_health_job.rb
class ContainerHealthJob < ApplicationJob
  queue_as :default
  
  def perform(container_id)
    container = Container.find_by(id: container_id)
    return unless container&.running?
    
    health = Containers::HealthChecker.call(container: container)
    
    container.update!(
      health_status: health.data[:status],
      last_health_check_at: Time.current,
      resource_usage: health.data[:stats]
    )
    
    # Reschedule if still running
    if container.reload.running?
      self.class.set(wait: 1.minute).perform_later(container_id)
    end
  end
end

# app/jobs/container_provision_job.rb
class ContainerProvisionJob < ApplicationJob
  queue_as :default
  
  def perform(project_id, auto_start: true)
    project = Project.find(project_id)
    
    result = Containers::Provisioner.call(project: project)
    
    if result.success?
      project.update!(status: 'created')
      
      if auto_start
        Containers::Launcher.call(container: result.data)
        project.update!(status: 'running')
      end
    else
      project.update!(status: 'error')
      Rails.logger.error("Container provisioning failed: #{result.errors}")
    end
  end
end

# app/jobs/container_cleanup_job.rb
class ContainerCleanupJob < ApplicationJob
  queue_as :low
  
  # Run daily to clean up orphaned containers
  def perform
    # Find containers that have been stopped for more than 7 days
    stale_containers = Container.where(status: 'stopped')
                                 .where('stopped_at < ?', 7.days.ago)
    
    stale_containers.find_each do |container|
      begin
        Docker::Client.instance.remove(container.docker_id, force: true)
        container.update!(status: 'removed')
      rescue Docker::Error::NotFoundError
        container.update!(status: 'removed')
      rescue => e
        Rails.logger.error("Failed to cleanup container #{container.id}: #{e.message}")
      end
    end
  end
end
```

---

## 📦 Required Gems

```ruby
# Gemfile additions

# Authentication
gem 'devise'

# Docker API
gem 'docker-api', '~> 2.2'

# Background jobs (Rails 8 already has solid_queue)
# gem 'solid_queue'

# JSON serialization
gem 'jsonapi-serializer'

# API rate limiting
gem 'rack-attack'

# Encrypted attributes (Rails 7+ has built-in)
# For extra sensitive data handling

# State machine (optional but useful)
gem 'aasm'

# Pagination
gem 'pagy'

# Production database
group :production do
  gem 'pg'
end

# Development & Testing
group :development, :test do
  gem 'rspec-rails'
  gem 'factory_bot_rails'
  gem 'faker'
end
```

---

## 🚀 Deployment

### Local Development

```bash
# Start with docker-compose for dependencies
docker-compose up -d postgres redis

# Run Rails
bin/rails server
```

### EC2 Deployment

```bash
# Prerequisites on EC2
sudo apt-get update
sudo apt-get install -y docker.io
sudo usermod -aG docker $USER

# Deploy with Kamal (built into Rails 8)
kamal setup
kamal deploy
```

### Environment Variables

```bash
# .env.production
DATABASE_URL=postgres://user:pass@localhost:5432/opensass
REDIS_URL=redis://localhost:6379/0
DOCKER_HOST=unix:///var/run/docker.sock

# OpenClaw
OPENCLAW_IMAGE=ghcr.io/openclaw/openclaw:latest
PORT_RANGE_START=19000
PORT_RANGE_END=20000
CONTAINER_MEMORY_LIMIT=1g
CONTAINER_CPU_LIMIT=1.0

# Domain
APP_DOMAIN=your-domain.com

# Rails
SECRET_KEY_BASE=your_secret_key
RAILS_ENV=production
```

---

## ✅ Implementation Checklist

### Phase 1: Foundation (Week 1-2)
- [ ] Initialize project with PostgreSQL
- [ ] Add Devise authentication
- [ ] Create User, Tenant, Membership models
- [ ] Basic tenant switching
- [ ] Web UI scaffolding

### Phase 2: Docker Integration (Week 3-4)
- [ ] Add docker-api gem
- [ ] Implement Docker::Client service
- [ ] Create Project, Container models
- [ ] Provisioner, Launcher, Stopper services
- [ ] Health checking job

### Phase 3: API Layer (Week 5-6)
- [ ] API token authentication
- [ ] Projects API controller
- [ ] Containers API controller
- [ ] LLM configs API controller
- [ ] API documentation

### Phase 3.5: Interactive Access (Week 6-7)
- [ ] Backend: WebTerminalChannel (ActionCable)
- [ ] Backend: Docker Exec Streamer Service
- [ ] Frontend: xterm.js integration
- [ ] UI: Terminal tab in Project view
- [ ] Security: Pundit authorization for shell access

### Phase 4: Polish (Week 7-8)
- [ ] Web UI improvements
- [ ] Real-time status updates (Turbo)
- [ ] Logging & monitoring
- [ ] Error handling
- [ ] Production deployment

---

*Implementation Plan Version: 1.0*
*Last Updated: February 5, 2026*
