# OpenClawSaaS - Modular Architecture Plan

## 🎯 Architecture Principles

### Core Principles
1. **Modularity First** - Separate concerns into Rails Engines and distinct modules
2. **Configuration over Code** - Behavior driven by configuration, not hard-coded logic
3. **Plugin Architecture** - Extensible system for adding new features
4. **Event-Driven** - Loose coupling through pub/sub events
5. **SOLID Principles** - Clean, maintainable, testable code
6. **API-First Design** - Everything accessible via well-documented APIs

---

## 📁 Project Structure

```
opensass/
├── app/                          # Main application
│   ├── controllers/
│   │   ├── api/                  # API controllers (versioned)
│   │   │   └── v1/
│   │   ├── admin/                # Admin panel controllers
│   │   └── application_controller.rb
│   ├── models/
│   │   ├── concerns/             # Reusable model concerns
│   │   └── application_record.rb
│   ├── services/                 # Service objects (business logic)
│   │   ├── base_service.rb
│   │   └── README.md
│   ├── operations/               # Complex multi-step operations
│   ├── queries/                  # Query objects for complex queries
│   ├── presenters/               # View presenters
│   ├── policies/                 # Authorization policies (Pundit)
│   ├── validators/               # Custom validators
│   ├── decorators/               # Object decorators
│   ├── notifiers/                # Notification dispatchers
│   ├── serializers/              # API response serializers
│   └── views/
├── engines/                      # Rails Engines (modular features)
│   ├── core/                     # Core functionality engine
│   ├── authentication/           # Auth engine (Devise wrapper)
│   ├── tenancy/                  # Multi-tenancy engine
│   ├── billing/                  # Billing & subscriptions engine
│   ├── containers/               # Docker container management
│   ├── openclaw_bridge/          # OpenClaw integration engine
│   └── admin_panel/              # Admin dashboard engine
├── lib/
│   ├── opensass/                 # Core library code
│   │   ├── configuration.rb      # Central configuration
│   │   ├── plugin_manager.rb     # Plugin system
│   │   ├── event_bus.rb          # Event pub/sub system
│   │   └── registry.rb           # Service registry
│   └── plugins/                  # Installable plugins
├── config/
│   ├── features/                 # Feature flag configurations
│   ├── providers/                # LLM provider configurations
│   └── initializers/
│       ├── opensass.rb           # Main config initializer
│       └── engines.rb            # Engine configuration
└── spec/                         # RSpec tests
    ├── support/
    │   ├── shared_examples/
    │   └── factories/
    └── engines/                  # Engine-specific tests
```

---

## 🧩 Rails Engines Architecture

### Why Rails Engines?
- **Isolation**: Each feature is self-contained
- **Testability**: Engines can be tested independently
- **Reusability**: Engines can be extracted to gems
- **Team Scalability**: Different teams can own different engines
- **Maintainability**: Clear boundaries reduce complexity

### Engine Structure

```
engines/
├── core/                         # 🏗️ Core Engine
│   ├── app/
│   │   ├── models/core/
│   │   │   ├── user.rb
│   │   │   ├── tenant.rb
│   │   │   └── settings.rb
│   │   ├── services/core/
│   │   └── controllers/core/
│   ├── config/routes.rb
│   ├── lib/core/
│   │   └── engine.rb
│   ├── spec/
│   └── core.gemspec
│
├── authentication/               # 🔐 Authentication Engine
│   ├── app/
│   │   ├── controllers/authentication/
│   │   │   ├── sessions_controller.rb
│   │   │   ├── registrations_controller.rb
│   │   │   └── api_tokens_controller.rb
│   │   ├── models/authentication/
│   │   │   └── api_token.rb
│   │   └── services/authentication/
│   │       ├── jwt_service.rb
│   │       ├── oauth_service.rb
│   │       └── two_factor_service.rb
│   ├── config/
│   │   └── routes.rb
│   └── lib/authentication/
│       ├── engine.rb
│       └── strategies/           # Auth strategies (pluggable)
│           ├── base_strategy.rb
│           ├── password_strategy.rb
│           ├── oauth_strategy.rb
│           └── saml_strategy.rb
│
├── tenancy/                      # 🏢 Multi-Tenancy Engine
│   ├── app/
│   │   ├── controllers/tenancy/
│   │   ├── models/tenancy/
│   │   │   ├── tenant.rb
│   │   │   ├── membership.rb
│   │   │   └── invitation.rb
│   │   └── services/tenancy/
│   │       ├── tenant_provisioner.rb
│   │       ├── subdomain_manager.rb
│   │       └── isolation_enforcer.rb
│   ├── middleware/
│   │   └── tenant_resolver.rb    # Rack middleware for tenant resolution
│   └── lib/tenancy/
│       ├── engine.rb
│       ├── current.rb            # Current.tenant accessor
│       └── scoped.rb             # Model concern for scoping
│
├── containers/                   # 🐳 Container Management Engine
│   ├── app/
│   │   ├── models/containers/
│   │   │   ├── instance.rb
│   │   │   ├── image.rb
│   │   │   └── port_allocation.rb
│   │   ├── services/containers/
│   │   │   ├── lifecycle_manager.rb
│   │   │   ├── health_monitor.rb
│   │   │   ├── resource_manager.rb
│   │   │   └── network_manager.rb
│   │   └── jobs/containers/
│   │       ├── provision_job.rb
│   │       ├── health_check_job.rb
│   │       └── cleanup_job.rb
│   └── lib/containers/
│       ├── engine.rb
│       ├── drivers/              # Container runtime drivers
│       │   ├── base_driver.rb
│       │   ├── docker_driver.rb
│       │   ├── podman_driver.rb
│       │   └── kubernetes_driver.rb
│       └── adapters/
│           ├── docker_api_adapter.rb
│           └── kubernetes_api_adapter.rb
│
├── openclaw_bridge/              # 🤖 OpenClaw Integration Engine
│   ├── app/
│   │   ├── models/openclaw_bridge/
│   │   │   ├── project.rb
│   │   │   ├── llm_configuration.rb
│   │   │   ├── agent_config.rb
│   │   │   └── session.rb
│   │   ├── services/openclaw_bridge/
│   │   │   ├── config_generator.rb
│   │   │   ├── gateway_client.rb
│   │   │   ├── webhook_handler.rb
│   │   │   └── session_proxy.rb
│   │   └── controllers/openclaw_bridge/
│   │       ├── projects_controller.rb
│   │       ├── configs_controller.rb
│   │       └── webhooks_controller.rb
│   └── lib/openclaw_bridge/
│       ├── engine.rb
│       ├── providers/            # LLM Provider adapters
│       │   ├── base_provider.rb
│       │   ├── openai_provider.rb
│       │   ├── anthropic_provider.rb
│       │   └── openrouter_provider.rb
│       └── templates/            # OpenClaw config templates
│           ├── basic.yml.erb
│           ├── advanced.yml.erb
│           └── enterprise.yml.erb
│
├── billing/                      # 💳 Billing Engine
│   ├── app/
│   │   ├── models/billing/
│   │   │   ├── subscription.rb
│   │   │   ├── plan.rb
│   │   │   ├── invoice.rb
│   │   │   └── usage_record.rb
│   │   ├── services/billing/
│   │   │   ├── meter_service.rb
│   │   │   ├── invoice_generator.rb
│   │   │   └── payment_processor.rb
│   │   └── controllers/billing/
│   └── lib/billing/
│       ├── engine.rb
│       └── gateways/             # Payment gateway adapters
│           ├── base_gateway.rb
│           ├── stripe_gateway.rb
│           └── paddle_gateway.rb
│
└── admin_panel/                  # 👨‍💼 Admin Dashboard Engine
    ├── app/
    │   ├── controllers/admin_panel/
    │   └── views/admin_panel/
    └── lib/admin_panel/
        └── engine.rb
```

---

## 🔧 Service Layer Architecture

### Service Object Pattern

All business logic lives in service objects, not models or controllers.

```ruby
# app/services/base_service.rb
module Services
  class BaseService
    include ActiveModel::Validations
    
    attr_reader :result, :errors
    
    def self.call(...)
      new(...).call
    end
    
    def initialize(params = {})
      @params = params
      @result = nil
      @errors = []
    end
    
    def call
      return failure(errors) unless valid?
      
      ActiveRecord::Base.transaction do
        perform
      end
      
      success? ? success(result) : failure(errors)
    rescue StandardError => e
      handle_error(e)
      failure(errors)
    end
    
    private
    
    def perform
      raise NotImplementedError
    end
    
    def success(data = nil)
      ServiceResult.new(success: true, data: data)
    end
    
    def failure(errors)
      ServiceResult.new(success: false, errors: errors)
    end
    
    def handle_error(error)
      @errors << error.message
      Rails.logger.error("#{self.class.name}: #{error.message}")
      Sentry.capture_exception(error) if defined?(Sentry)
    end
  end
  
  class ServiceResult
    attr_reader :data, :errors
    
    def initialize(success:, data: nil, errors: [])
      @success = success
      @data = data
      @errors = Array(errors)
    end
    
    def success?
      @success
    end
    
    def failure?
      !success?
    end
    
    def on_success
      yield(data) if success?
      self
    end
    
    def on_failure
      yield(errors) if failure?
      self
    end
  end
end
```

### Example Service Implementation

```ruby
# engines/containers/app/services/containers/lifecycle_manager.rb
module Containers
  module Services
    class LifecycleManager < ::Services::BaseService
      validates :project, presence: true
      validates :action, inclusion: { in: %w[create start stop restart destroy] }
      
      def initialize(project:, action:, options: {})
        super()
        @project = project
        @action = action
        @options = options
      end
      
      private
      
      def perform
        @result = case @action
                  when 'create' then create_container
                  when 'start' then start_container
                  when 'stop' then stop_container
                  when 'restart' then restart_container
                  when 'destroy' then destroy_container
                  end
        
        emit_event("container.#{@action}", container: @result)
      end
      
      def create_container
        driver.create(
          image: image_config,
          env: environment_variables,
          resources: resource_limits,
          network: network_config
        )
      end
      
      def driver
        @driver ||= Containers::DriverRegistry.resolve(
          OpenSass.config.container_driver
        )
      end
      
      def emit_event(name, payload)
        OpenSass::EventBus.publish(name, payload.merge(project: @project))
      end
    end
  end
end
```

### Web Terminal Architecture

> **Implementation Status**: ✅ Completed (2026-02-07)

#### Terminal Data Flow
```
[Browser/DOM Terminal] <=> [ActionCable/WebSocket] <=> [Rails Channel] <=> [Docker Exec API] <=> [Container/sh]
```

#### Components
1. **Frontend**: Custom DOM-based terminal wrapped in a Stimulus controller (`terminal_controller.js`).
   - Click-to-connect lazy loading (connection established on user click)
   - Fullscreen toggle with ESC key support
   - Command history (↑/↓ arrows)
   - Color-coded output
2. **ActionCable Channel**: `WebTerminalChannel` handles authentication and command execution.
3. **Backend**: `Docker::Container#exec` executes commands via `sh -c` wrapper.

> **Note**: Originally planned to use `xterm.js`, but CDN ESM import compatibility issues led to using a simpler custom DOM-based terminal that works reliably.

#### Security
- **Authentication**: Standard Rails session/Devise auth for WebSocket connection.
- **Authorization**: Project access check in Channel `subscribed` method to ensure user owns project.
- **Isolation**: Docker Exec runs inside the specific tenant's container.

---

## 📡 Event-Driven Architecture

### Event Bus Implementation

```ruby
# lib/opensass/event_bus.rb
module OpenSass
  class EventBus
    include Singleton
    
    def initialize
      @subscribers = Hash.new { |h, k| h[k] = [] }
      @async_subscribers = Hash.new { |h, k| h[k] = [] }
    end
    
    class << self
      delegate :publish, :subscribe, :subscribe_async, :clear!, to: :instance
    end
    
    # Synchronous publish
    def publish(event_name, payload = {})
      event = Event.new(name: event_name, payload: payload)
      
      # Sync subscribers
      @subscribers[event_name].each do |subscriber|
        subscriber.call(event)
      end
      
      # Async subscribers (via background job)
      @async_subscribers[event_name].each do |subscriber|
        EventDispatcherJob.perform_later(subscriber.to_s, event.to_h)
      end
      
      event
    end
    
    # Subscribe synchronously
    def subscribe(event_pattern, &handler)
      matching_events(event_pattern).each do |event_name|
        @subscribers[event_name] << handler
      end
    end
    
    # Subscribe asynchronously (processed by background job)
    def subscribe_async(event_pattern, handler_class)
      matching_events(event_pattern).each do |event_name|
        @async_subscribers[event_name] << handler_class
      end
    end
    
    def clear!
      @subscribers.clear
      @async_subscribers.clear
    end
    
    private
    
    def matching_events(pattern)
      if pattern.include?('*')
        # Wildcard pattern matching
        [pattern]
      else
        [pattern]
      end
    end
  end
  
  class Event
    attr_reader :name, :payload, :timestamp, :id
    
    def initialize(name:, payload:)
      @id = SecureRandom.uuid
      @name = name
      @payload = payload
      @timestamp = Time.current
    end
    
    def to_h
      { id: id, name: name, payload: payload, timestamp: timestamp }
    end
  end
end
```

### Event Subscribers (Listeners)

```ruby
# config/initializers/event_subscriptions.rb
Rails.application.config.after_initialize do
  # Container lifecycle events
  OpenSass::EventBus.subscribe('container.created') do |event|
    Containers::HealthMonitor.schedule_check(event.payload[:container])
  end
  
  OpenSass::EventBus.subscribe('container.started') do |event|
    Tenancy::SubdomainManager.activate(event.payload[:project].tenant)
  end
  
  OpenSass::EventBus.subscribe_async('container.*', AuditLogHandler)
  OpenSass::EventBus.subscribe_async('container.created', UsageMeterHandler)
  
  # User events
  OpenSass::EventBus.subscribe_async('user.registered', WelcomeEmailHandler)
  OpenSass::EventBus.subscribe_async('user.registered', OnboardingHandler)
  
  # Billing events
  OpenSass::EventBus.subscribe('subscription.created') do |event|
    Billing::ProvisioningService.call(subscription: event.payload[:subscription])
  end
end
```

---

## ⚙️ Configuration System

### Central Configuration

```ruby
# lib/opensass/configuration.rb
module OpenSass
  class << self
    def config
      @config ||= Configuration.new
    end
    
    def configure
      yield(config)
    end
  end
  
  class Configuration
    include ActiveSupport::Configurable
    
    # Core settings
    config_accessor :app_name, default: 'OpenClawSaaS'
    config_accessor :app_domain, default: 'localhost'
    config_accessor :admin_emails, default: []
    
    # Multi-tenancy
    config_accessor :tenant_resolver, default: :subdomain  # :subdomain, :path, :header
    config_accessor :tenant_isolation, default: :row       # :row, :schema, :database
    config_accessor :default_tenant_plan, default: 'free'
    
    # Container management
    config_accessor :container_driver, default: :docker    # :docker, :podman, :kubernetes
    config_accessor :container_image, default: 'ghcr.io/openclaw/openclaw:latest'
    config_accessor :container_port_range, default: 19000..20000
    config_accessor :container_memory_limit, default: '1g'
    config_accessor :container_cpu_limit, default: 1.0
    config_accessor :container_idle_timeout, default: 24.hours
    
    # OpenClaw
    config_accessor :openclaw_default_model, default: 'anthropic/claude-3-5-sonnet'
    config_accessor :openclaw_sandbox_enabled, default: true
    config_accessor :openclaw_allowed_tools, default: %w[exec read write edit]
    
    # Feature flags
    config_accessor :features, default: {}
    
    # Plugins
    config_accessor :plugins, default: []
    
    # Billing
    config_accessor :billing_enabled, default: false
    config_accessor :billing_provider, default: :stripe
    config_accessor :trial_days, default: 14
    
    # Security
    config_accessor :session_timeout, default: 24.hours
    config_accessor :api_rate_limit, default: 1000  # per hour
    config_accessor :max_projects_per_tenant, default: 5
    
    def feature_enabled?(name)
      features.fetch(name.to_sym, false)
    end
    
    def enable_feature!(name)
      features[name.to_sym] = true
    end
    
    def disable_feature!(name)
      features[name.to_sym] = false
    end
  end
end
```

### Configuration Initializer

```ruby
# config/initializers/opensass.rb
OpenSass.configure do |config|
  # Core
  config.app_name = ENV.fetch('APP_NAME', 'OpenClawSaaS')
  config.app_domain = ENV.fetch('APP_DOMAIN', 'localhost')
  config.admin_emails = ENV.fetch('ADMIN_EMAILS', '').split(',')
  
  # Multi-tenancy
  config.tenant_resolver = ENV.fetch('TENANT_RESOLVER', 'subdomain').to_sym
  config.tenant_isolation = ENV.fetch('TENANT_ISOLATION', 'row').to_sym
  
  # Container management
  config.container_driver = ENV.fetch('CONTAINER_DRIVER', 'docker').to_sym
  config.container_image = ENV.fetch('OPENCLAW_IMAGE', 'ghcr.io/openclaw/openclaw:latest')
  config.container_port_range = Range.new(
    ENV.fetch('PORT_RANGE_START', 19000).to_i,
    ENV.fetch('PORT_RANGE_END', 20000).to_i
  )
  
  # Features (can be overridden per-tenant)
  config.features = {
    team_invitations: true,
    custom_domains: false,
    api_access: true,
    webhook_notifications: true,
    advanced_analytics: false,
    white_labeling: false
  }
  
  # Plugins
  config.plugins = %w[
    OpenSass::Plugins::AuditLog
    OpenSass::Plugins::Notifications
  ]
  
  # Billing
  config.billing_enabled = ENV['BILLING_ENABLED'] == 'true'
  config.billing_provider = ENV.fetch('BILLING_PROVIDER', 'stripe').to_sym
end
```

### Per-Tenant Configuration Override

```ruby
# engines/tenancy/app/models/tenancy/tenant.rb
module Tenancy
  class Tenant < ApplicationRecord
    store_accessor :settings,
      :custom_domain,
      :max_projects,
      :allowed_features,
      :branding,
      :llm_defaults
    
    def feature_enabled?(name)
      return false unless allowed_features.is_a?(Array)
      
      # Check global config first, then tenant override
      global_enabled = OpenSass.config.feature_enabled?(name)
      tenant_override = allowed_features.include?(name.to_s)
      
      global_enabled || tenant_override
    end
    
    def effective_config
      OpenSass.config.to_h.merge(
        max_projects: max_projects || OpenSass.config.max_projects_per_tenant,
        features: merged_features
      )
    end
    
    private
    
    def merged_features
      OpenSass.config.features.merge(
        (allowed_features || []).index_with { true }
      )
    end
  end
end
```

---

## 🔌 Plugin System

### Plugin Manager

```ruby
# lib/opensass/plugin_manager.rb
module OpenSass
  class PluginManager
    include Singleton
    
    attr_reader :plugins
    
    def initialize
      @plugins = {}
      @hooks = Hash.new { |h, k| h[k] = [] }
    end
    
    class << self
      delegate :register, :load_all, :hook, :run_hooks, to: :instance
    end
    
    def register(plugin_class)
      plugin = plugin_class.new
      @plugins[plugin.name] = plugin
      
      plugin.registered_hooks.each do |hook_name, handler|
        @hooks[hook_name] << handler
      end
      
      plugin.on_register
      Rails.logger.info "Plugin registered: #{plugin.name}"
    end
    
    def load_all
      OpenSass.config.plugins.each do |plugin_class_name|
        plugin_class = plugin_class_name.constantize
        register(plugin_class)
      rescue NameError => e
        Rails.logger.error "Failed to load plugin: #{plugin_class_name} - #{e.message}"
      end
    end
    
    def run_hooks(hook_name, context = {})
      @hooks[hook_name].each do |handler|
        handler.call(context)
      rescue StandardError => e
        Rails.logger.error "Hook error (#{hook_name}): #{e.message}"
      end
    end
    
    def hook(hook_name, &block)
      @hooks[hook_name] << block
    end
  end
  
  # Base plugin class
  class Plugin
    class << self
      def name(value = nil)
        @name = value if value
        @name || self.class.name.demodulize.underscore
      end
    end
    
    def name
      self.class.name
    end
    
    def registered_hooks
      {}
    end
    
    def on_register
      # Override in subclasses
    end
  end
end
```

### Example Plugin

```ruby
# lib/plugins/audit_log/plugin.rb
module OpenSass
  module Plugins
    class AuditLog < OpenSass::Plugin
      name 'audit_log'
      
      def registered_hooks
        {
          'container.created' => method(:log_container_created),
          'container.destroyed' => method(:log_container_destroyed),
          'user.login' => method(:log_user_login),
          'tenant.settings_changed' => method(:log_settings_change)
        }
      end
      
      def on_register
        Rails.logger.info "AuditLog plugin initialized"
      end
      
      private
      
      def log_container_created(context)
        AuditLog.create!(
          tenant: context[:tenant],
          action: 'container.created',
          actor: context[:user],
          target: context[:container],
          metadata: context[:metadata]
        )
      end
      
      def log_user_login(context)
        AuditLog.create!(
          tenant: context[:tenant],
          action: 'user.login',
          actor: context[:user],
          ip_address: context[:ip_address],
          user_agent: context[:user_agent]
        )
      end
    end
  end
end
```

---

## 🔀 Driver Pattern for Extensibility

### Container Driver Interface

```ruby
# engines/containers/lib/containers/drivers/base_driver.rb
module Containers
  module Drivers
    class BaseDriver
      class << self
        def driver_name
          raise NotImplementedError
        end
      end
      
      def initialize(config = {})
        @config = config
      end
      
      # Lifecycle methods
      def create(image:, env:, resources:, network:)
        raise NotImplementedError
      end
      
      def start(container_id)
        raise NotImplementedError
      end
      
      def stop(container_id, timeout: 30)
        raise NotImplementedError
      end
      
      def restart(container_id)
        stop(container_id)
        start(container_id)
      end
      
      def destroy(container_id, force: false)
        raise NotImplementedError
      end
      
      # Status methods
      def status(container_id)
        raise NotImplementedError
      end
      
      def logs(container_id, tail: 100)
        raise NotImplementedError
      end
      
      def stats(container_id)
        raise NotImplementedError
      end
      
      # Health check
      def healthy?(container_id)
        raise NotImplementedError
      end
    end
  end
end
```

### Docker Driver Implementation

```ruby
# engines/containers/lib/containers/drivers/docker_driver.rb
require 'docker-api'

module Containers
  module Drivers
    class DockerDriver < BaseDriver
      def self.driver_name
        :docker
      end
      
      def initialize(config = {})
        super
        @connection = Docker::Connection.new(
          config[:host] || 'unix:///var/run/docker.sock',
          config[:options] || {}
        )
      end
      
      def create(image:, env:, resources:, network:)
        container = Docker::Container.create(
          {
            'Image' => image,
            'Env' => format_env(env),
            'HostConfig' => build_host_config(resources, network),
            'Labels' => default_labels
          },
          @connection
        )
        
        ContainerInfo.new(
          id: container.id,
          name: container.info['Name'],
          status: 'created',
          driver: :docker
        )
      end
      
      def start(container_id)
        container = Docker::Container.get(container_id, {}, @connection)
        container.start
        build_container_info(container.refresh!)
      end
      
      def stop(container_id, timeout: 30)
        container = Docker::Container.get(container_id, {}, @connection)
        container.stop('timeout' => timeout)
        build_container_info(container.refresh!)
      end
      
      def destroy(container_id, force: false)
        container = Docker::Container.get(container_id, {}, @connection)
        container.delete(force: force)
        true
      end
      
      def status(container_id)
        container = Docker::Container.get(container_id, {}, @connection)
        build_container_info(container)
      rescue Docker::Error::NotFoundError
        ContainerInfo.new(id: container_id, status: 'not_found')
      end
      
      def logs(container_id, tail: 100)
        container = Docker::Container.get(container_id, {}, @connection)
        container.logs(stdout: true, stderr: true, tail: tail)
      end
      
      def healthy?(container_id)
        info = status(container_id)
        info.status == 'running' && info.health == 'healthy'
      end
      
      private
      
      def format_env(env_hash)
        env_hash.map { |k, v| "#{k}=#{v}" }
      end
      
      def build_host_config(resources, network)
        {
          'Memory' => parse_memory(resources[:memory]),
          'NanoCPUs' => (resources[:cpus].to_f * 1_000_000_000).to_i,
          'PortBindings' => build_port_bindings(network[:port]),
          'NetworkMode' => network[:mode] || 'bridge',
          'Binds' => resources[:volumes] || []
        }
      end
      
      def parse_memory(memory_string)
        return memory_string if memory_string.is_a?(Integer)
        
        case memory_string.to_s
        when /(\d+)g/i then Regexp.last_match(1).to_i.gigabytes
        when /(\d+)m/i then Regexp.last_match(1).to_i.megabytes
        else 512.megabytes
        end
      end
    end
  end
end
```

### Driver Registry

```ruby
# engines/containers/lib/containers/driver_registry.rb
module Containers
  class DriverRegistry
    @drivers = {}
    
    class << self
      def register(driver_class)
        @drivers[driver_class.driver_name] = driver_class
      end
      
      def resolve(name)
        driver_class = @drivers[name.to_sym]
        raise UnknownDriverError, "Unknown driver: #{name}" unless driver_class
        
        driver_class.new(driver_config(name))
      end
      
      def available_drivers
        @drivers.keys
      end
      
      private
      
      def driver_config(name)
        Rails.application.config_for(:containers, env: Rails.env)[name] || {}
      end
    end
  end
  
  # Auto-register built-in drivers
  DriverRegistry.register(Drivers::DockerDriver)
  # DriverRegistry.register(Drivers::PodmanDriver)
  # DriverRegistry.register(Drivers::KubernetesDriver)
end
```

---

## 🌐 API Design

### Versioned API Controllers

```ruby
# app/controllers/api/v1/base_controller.rb
module Api
  module V1
    class BaseController < ActionController::API
      include ActionController::MimeResponds
      include Pundit::Authorization
      
      before_action :authenticate_request!
      before_action :set_tenant
      around_action :handle_exceptions
      
      rescue_from Pundit::NotAuthorizedError, with: :forbidden
      rescue_from ActiveRecord::RecordNotFound, with: :not_found
      
      private
      
      def authenticate_request!
        token = request.headers['Authorization']&.split(' ')&.last
        @current_user = Authentication::JwtService.decode(token)
        
        render_unauthorized unless @current_user
      end
      
      def set_tenant
        Tenancy::Current.tenant = @current_user&.current_tenant
      end
      
      def handle_exceptions
        yield
      rescue StandardError => e
        render_error(e)
      end
      
      def render_success(data, status: :ok, meta: {})
        render json: {
          success: true,
          data: data,
          meta: meta
        }, status: status
      end
      
      def render_error(error, status: :unprocessable_entity)
        render json: {
          success: false,
          error: {
            message: error.message,
            code: error.class.name.demodulize.underscore
          }
        }, status: status
      end
      
      def render_unauthorized
        render json: { error: 'Unauthorized' }, status: :unauthorized
      end
      
      def forbidden
        render json: { error: 'Forbidden' }, status: :forbidden
      end
      
      def not_found
        render json: { error: 'Not found' }, status: :not_found
      end
    end
  end
end
```

### Resource Controller Example

```ruby
# app/controllers/api/v1/projects_controller.rb
module Api
  module V1
    class ProjectsController < BaseController
      before_action :set_project, only: %i[show update destroy start stop]
      
      def index
        projects = policy_scope(current_tenant.projects)
        render_success(ProjectSerializer.new(projects).serializable_hash)
      end
      
      def show
        authorize @project
        render_success(ProjectSerializer.new(@project, include: [:container]).serializable_hash)
      end
      
      def create
        authorize Project
        
        result = OpenclawBridge::Services::ProjectProvisioner.call(
          tenant: current_tenant,
          user: current_user,
          params: project_params
        )
        
        if result.success?
          render_success(ProjectSerializer.new(result.data).serializable_hash, status: :created)
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end
      
      def update
        authorize @project
        
        if @project.update(project_params)
          render_success(ProjectSerializer.new(@project).serializable_hash)
        else
          render json: { errors: @project.errors }, status: :unprocessable_entity
        end
      end
      
      def destroy
        authorize @project
        
        result = Containers::Services::LifecycleManager.call(
          project: @project,
          action: 'destroy'
        )
        
        if result.success?
          head :no_content
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end
      
      # Custom actions
      def start
        authorize @project, :manage?
        
        result = Containers::Services::LifecycleManager.call(
          project: @project,
          action: 'start'
        )
        
        render_lifecycle_result(result)
      end
      
      def stop
        authorize @project, :manage?
        
        result = Containers::Services::LifecycleManager.call(
          project: @project,
          action: 'stop'
        )
        
        render_lifecycle_result(result)
      end
      
      private
      
      def set_project
        @project = current_tenant.projects.find(params[:id])
      end
      
      def project_params
        params.require(:project).permit(:name, :description, settings: {})
      end
      
      def render_lifecycle_result(result)
        if result.success?
          render_success(ContainerSerializer.new(result.data).serializable_hash)
        else
          render json: { errors: result.errors }, status: :unprocessable_entity
        end
      end
    end
  end
end
```

---

## 🧪 Testing Architecture

### Shared Examples

```ruby
# spec/support/shared_examples/api_authentication.rb
RSpec.shared_examples 'requires authentication' do
  context 'without authentication' do
    before { request.headers['Authorization'] = nil }
    
    it 'returns 401 unauthorized' do
      subject
      expect(response).to have_http_status(:unauthorized)
    end
  end
end

RSpec.shared_examples 'requires tenant access' do
  context 'accessing another tenant resource' do
    let(:other_tenant) { create(:tenant) }
    
    before do
      # Switch to different tenant
      Tenancy::Current.tenant = other_tenant
    end
    
    it 'returns 404 not found' do
      subject
      expect(response).to have_http_status(:not_found)
    end
  end
end
```

### Service Object Testing

```ruby
# spec/engines/containers/services/lifecycle_manager_spec.rb
require 'rails_helper'

RSpec.describe Containers::Services::LifecycleManager do
  let(:project) { create(:project) }
  let(:driver) { instance_double(Containers::Drivers::DockerDriver) }
  
  before do
    allow(Containers::DriverRegistry).to receive(:resolve).and_return(driver)
  end
  
  describe '#call' do
    context 'when creating container' do
      subject { described_class.call(project: project, action: 'create') }
      
      let(:container_info) { build(:container_info) }
      
      before do
        allow(driver).to receive(:create).and_return(container_info)
      end
      
      it 'creates container via driver' do
        expect(driver).to receive(:create).with(
          hash_including(image: OpenSass.config.container_image)
        )
        subject
      end
      
      it 'returns success result' do
        expect(subject).to be_success
      end
      
      it 'publishes container.created event' do
        expect(OpenSass::EventBus).to receive(:publish)
          .with('container.create', hash_including(project: project))
        subject
      end
    end
    
    context 'when driver fails' do
      before do
        allow(driver).to receive(:create).and_raise(Docker::Error::ServerError)
      end
      
      it 'returns failure result' do
        result = described_class.call(project: project, action: 'create')
        expect(result).to be_failure
      end
    end
  end
end
```

---

## 📊 Database Migrations Strategy

### Engine Migrations

Each engine manages its own migrations:

```ruby
# engines/tenancy/db/migrate/20260205000001_create_tenancy_tables.rb
class CreateTenancyTables < ActiveRecord::Migration[8.0]
  def change
    create_table :tenancy_tenants do |t|
      t.string :name, null: false
      t.string :subdomain, null: false, index: { unique: true }
      t.string :plan, default: 'free'
      t.jsonb :settings, default: {}
      t.datetime :trial_ends_at
      t.timestamps
    end
    
    create_table :tenancy_memberships do |t|
      t.references :tenant, null: false, foreign_key: { to_table: :tenancy_tenants }
      t.references :user, null: false, foreign_key: true
      t.string :role, default: 'member'
      t.timestamps
      
      t.index [:tenant_id, :user_id], unique: true
    end
    
    create_table :tenancy_invitations do |t|
      t.references :tenant, null: false, foreign_key: { to_table: :tenancy_tenants }
      t.references :inviter, null: false, foreign_key: { to_table: :users }
      t.string :email, null: false
      t.string :role, default: 'member'
      t.string :token, null: false, index: { unique: true }
      t.datetime :accepted_at
      t.datetime :expires_at, null: false
      t.timestamps
    end
  end
end
```

### Install Generator for Engines

```ruby
# engines/tenancy/lib/generators/tenancy/install_generator.rb
module Tenancy
  module Generators
    class InstallGenerator < Rails::Generators::Base
      include Rails::Generators::Migration
      
      source_root File.expand_path('templates', __dir__)
      
      def self.next_migration_number(dirname)
        Time.current.strftime('%Y%m%d%H%M%S')
      end
      
      def copy_migrations
        migration_template 'create_tenancy_tables.rb', 
                          'db/migrate/create_tenancy_tables.rb'
      end
      
      def add_routes
        route "mount Tenancy::Engine => '/tenancy'"
      end
      
      def show_readme
        readme 'README.md'
      end
    end
  end
end
```

---

## 🔄 Deployment Architecture

```
Production Deployment (Kamal)
=============================

┌────────────────────────────────────────────────────────────────┐
│                        Load Balancer                            │
│                    (Nginx / Traefik / ALB)                      │
│                     *.openclaw-saas.com                         │
└────────────────────────────────────────────────────────────────┘
                              │
          ┌───────────────────┼───────────────────┐
          ▼                   ▼                   ▼
┌──────────────────┐ ┌──────────────────┐ ┌──────────────────┐
│   Rails App 1    │ │   Rails App 2    │ │   Rails App 3    │
│   (Puma)         │ │   (Puma)         │ │   (Puma)         │
└──────────────────┘ └──────────────────┘ └──────────────────┘
          │                   │                   │
          └───────────────────┼───────────────────┘
                              │
          ┌───────────────────┼───────────────────┐
          ▼                   ▼                   ▼
┌──────────────────┐ ┌──────────────────┐ ┌──────────────────┐
│   PostgreSQL     │ │     Redis        │ │  Container Host  │
│   Primary        │ │   (Cache/Jobs)   │ │  (Docker Engine) │
└──────────────────┘ └──────────────────┘ └──────────────────┘
          │                                       │
          ▼                                       ▼
┌──────────────────┐               ┌──────────────────────────┐
│   PostgreSQL     │               │   Tenant Containers       │
│   Replica        │               │   ┌─────┐ ┌─────┐ ┌─────┐│
└──────────────────┘               │   │OC-1 │ │OC-2 │ │OC-N ││
                                   │   └─────┘ └─────┘ └─────┘│
                                   └──────────────────────────┘
```

---

## 📋 Implementation Checklist

### Phase 1: Foundation (Week 1-2)
- [ ] Set up engine structure
- [ ] Implement Core engine (User model)
- [ ] Implement Authentication engine (Devise + JWT)
- [ ] Implement Tenancy engine (multi-tenant foundation)
- [ ] Create base service object pattern
- [ ] Set up event bus
- [ ] Configure plugin system

### Phase 2: Container Management (Week 3-4)
- [ ] Implement Containers engine
- [ ] Docker driver implementation
- [ ] Port allocation service
- [ ] Health monitoring job
- [ ] Container lifecycle service

### Phase 3: OpenClaw Integration (Week 5-6)
- [ ] Implement OpenclawBridge engine
- [ ] Project provisioning service
- [ ] LLM configuration management
- [ ] Config template generation
- [ ] Gateway token management

### Phase 4: Routing & Access (Week 7-8)
- [ ] Subdomain middleware
- [ ] Nginx/Traefik configuration
- [ ] Session proxy for WebChat
- [ ] API authentication

### Phase 5: Polish & Deploy (Week 9-10)
- [ ] Admin panel engine
- [ ] Billing engine (basic)
- [ ] Production deployment
- [ ] Documentation

---

## 🎯 Key Benefits of This Architecture

| Benefit | How It's Achieved |
|---------|-------------------|
| **Modularity** | Rails Engines separate concerns |
| **Testability** | Service objects with clear interfaces |
| **Extensibility** | Plugin system + driver pattern |
| **Configurability** | Central config + per-tenant overrides |
| **Maintainability** | Clear boundaries, single responsibility |
| **Scalability** | Stateless design, swappable drivers |
| **Team Scalability** | Engines can be owned by different teams |

---

*Architecture Version: 1.0*
*Last Updated: February 5, 2026*
