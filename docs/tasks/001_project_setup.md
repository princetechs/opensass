# Task 001: Project Setup & Configuration

## Objective
Set up the Rails project with required gems, database configuration, and base structure.

## Prerequisites
- None (this is the first task)

## Steps

### 1. Update Gemfile
Add these gems to the Gemfile:

```ruby
# Authentication
gem 'devise'

# Docker API
gem 'docker-api', '~> 2.2'

# JSON API serialization
gem 'jsonapi-serializer'

# Rate limiting
gem 'rack-attack'

# Pagination
gem 'pagy'

# State machine
gem 'aasm'

# Production database
gem 'pg', group: :production

group :development, :test do
  gem 'rspec-rails'
  gem 'factory_bot_rails'
  gem 'faker'
  gem 'shoulda-matchers'
  gem 'database_cleaner-active_record'
end
```

### 2. Install gems
```bash
bundle install
```

### 3. Install RSpec
```bash
bin/rails generate rspec:install
```

### 4. Configure RSpec
Create/update `spec/rails_helper.rb`:
```ruby
# Add to spec/rails_helper.rb
require 'spec_helper'
ENV['RAILS_ENV'] ||= 'test'
require_relative '../config/environment'
abort("The Rails environment is running in production mode!") if Rails.env.production?
require 'rspec/rails'
require 'factory_bot_rails'
require 'shoulda/matchers'

Dir[Rails.root.join('spec', 'support', '**', '*.rb')].sort.each { |f| require f }

begin
  ActiveRecord::Migration.maintain_test_schema!
rescue ActiveRecord::PendingMigrationError => e
  abort e.to_s.strip
end

RSpec.configure do |config|
  config.fixture_paths = [Rails.root.join('spec/fixtures')]
  config.use_transactional_fixtures = true
  config.infer_spec_type_from_file_location!
  config.filter_rails_from_backtrace!
  
  config.include FactoryBot::Syntax::Methods
end

Shoulda::Matchers.configure do |config|
  config.integrate do |with|
    with.test_framework :rspec
    with.library :rails
  end
end
```

### 5. Create base service class
Create `app/services/base_service.rb`:
```ruby
class BaseService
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
    ActiveRecord::Base.transaction do
      perform
    end
    
    success? ? success_response : failure_response
  rescue StandardError => e
    handle_error(e)
    failure_response
  end

  def success?
    @errors.empty?
  end

  private

  def perform
    raise NotImplementedError, "#{self.class} must implement #perform"
  end

  def add_error(message)
    @errors << message
  end

  def success_response
    ServiceResult.new(success: true, data: @result, errors: [])
  end

  def failure_response
    ServiceResult.new(success: false, data: nil, errors: @errors)
  end

  def handle_error(error)
    @errors << error.message
    Rails.logger.error("#{self.class.name}: #{error.message}\n#{error.backtrace.first(5).join("\n")}")
  end
end

class ServiceResult
  attr_reader :data, :errors

  def initialize(success:, data:, errors:)
    @success = success
    @data = data
    @errors = errors
  end

  def success?
    @success
  end

  def failure?
    !success?
  end

  def on_success
    yield(data) if success? && block_given?
    self
  end

  def on_failure
    yield(errors) if failure? && block_given?
    self
  end
end
```

### 6. Create OpenSass configuration
Create `lib/opensass/configuration.rb`:
```ruby
module OpenSass
  class << self
    def config
      @config ||= Configuration.new
    end

    def configure
      yield(config) if block_given?
    end
  end

  class Configuration
    attr_accessor :app_name,
                  :app_domain,
                  :docker_host,
                  :openclaw_image,
                  :port_range_start,
                  :port_range_end,
                  :container_memory_limit,
                  :container_cpu_limit

    def initialize
      @app_name = 'OpenClawSaaS'
      @app_domain = 'localhost'
      @docker_host = 'unix:///var/run/docker.sock'
      @openclaw_image = 'ghcr.io/openclaw/openclaw:latest'
      @port_range_start = 19000
      @port_range_end = 20000
      @container_memory_limit = '1g'
      @container_cpu_limit = 1.0
    end

    def port_range
      port_range_start..port_range_end
    end
  end
end
```

### 7. Create initializer
Create `config/initializers/opensass.rb`:
```ruby
require_relative '../../lib/opensass/configuration'

OpenSass.configure do |config|
  config.app_name = ENV.fetch('APP_NAME', 'OpenClawSaaS')
  config.app_domain = ENV.fetch('APP_DOMAIN', 'localhost')
  config.docker_host = ENV.fetch('DOCKER_HOST', 'unix:///var/run/docker.sock')
  config.openclaw_image = ENV.fetch('OPENCLAW_IMAGE', 'ghcr.io/openclaw/openclaw:latest')
  config.port_range_start = ENV.fetch('PORT_RANGE_START', 19000).to_i
  config.port_range_end = ENV.fetch('PORT_RANGE_END', 20000).to_i
  config.container_memory_limit = ENV.fetch('CONTAINER_MEMORY_LIMIT', '1g')
  config.container_cpu_limit = ENV.fetch('CONTAINER_CPU_LIMIT', 1.0).to_f
end
```

### 8. Create directory structure
```bash
mkdir -p app/services
mkdir -p app/serializers
mkdir -p spec/factories
mkdir -p spec/services
mkdir -p spec/requests/api/v1
mkdir -p spec/support
```

---

## Test Cases

Create `spec/tasks/task_001_spec.rb`:

```ruby
require 'rails_helper'

RSpec.describe 'Task 001: Project Setup', type: :task do
  describe 'Gems installation' do
    it 'has devise gem loaded' do
      expect(defined?(Devise)).to be_truthy
    end

    it 'has docker-api gem loaded' do
      expect(defined?(Docker)).to be_truthy
    end

    it 'has rspec-rails gem loaded' do
      expect(defined?(RSpec::Rails)).to be_truthy
    end

    it 'has factory_bot_rails gem loaded' do
      expect(defined?(FactoryBot)).to be_truthy
    end

    it 'has pagy gem loaded' do
      expect(defined?(Pagy)).to be_truthy
    end

    it 'has aasm gem loaded' do
      expect(defined?(AASM)).to be_truthy
    end
  end

  describe 'BaseService class' do
    it 'exists and is defined' do
      expect(defined?(BaseService)).to eq('constant')
    end

    it 'responds to .call class method' do
      expect(BaseService).to respond_to(:call)
    end

    it 'raises NotImplementedError for #perform' do
      expect { BaseService.call }.to raise_error(NotImplementedError)
    end
  end

  describe 'ServiceResult class' do
    it 'exists and is defined' do
      expect(defined?(ServiceResult)).to eq('constant')
    end

    it 'can create a success result' do
      result = ServiceResult.new(success: true, data: { foo: 'bar' }, errors: [])
      expect(result.success?).to be true
      expect(result.data).to eq({ foo: 'bar' })
    end

    it 'can create a failure result' do
      result = ServiceResult.new(success: false, data: nil, errors: ['Something went wrong'])
      expect(result.failure?).to be true
      expect(result.errors).to include('Something went wrong')
    end

    it 'supports on_success callback' do
      result = ServiceResult.new(success: true, data: 'test', errors: [])
      received = nil
      result.on_success { |data| received = data }
      expect(received).to eq('test')
    end

    it 'supports on_failure callback' do
      result = ServiceResult.new(success: false, data: nil, errors: ['error'])
      received = nil
      result.on_failure { |errors| received = errors }
      expect(received).to eq(['error'])
    end
  end

  describe 'OpenSass configuration' do
    it 'has OpenSass module defined' do
      expect(defined?(OpenSass)).to eq('constant')
    end

    it 'has Configuration class' do
      expect(defined?(OpenSass::Configuration)).to eq('constant')
    end

    it 'returns a configuration object' do
      expect(OpenSass.config).to be_a(OpenSass::Configuration)
    end

    it 'has default app_name' do
      expect(OpenSass.config.app_name).to eq('OpenClawSaaS')
    end

    it 'has default docker_host' do
      expect(OpenSass.config.docker_host).to eq('unix:///var/run/docker.sock')
    end

    it 'has default openclaw_image' do
      expect(OpenSass.config.openclaw_image).to include('openclaw')
    end

    it 'has port_range method' do
      expect(OpenSass.config.port_range).to be_a(Range)
    end

    it 'allows configuration via block' do
      OpenSass.configure do |config|
        config.app_name = 'TestApp'
      end
      expect(OpenSass.config.app_name).to eq('TestApp')
      # Reset for other tests
      OpenSass.config.app_name = 'OpenClawSaaS'
    end
  end

  describe 'Directory structure' do
    it 'has app/services directory' do
      expect(Dir.exist?(Rails.root.join('app/services'))).to be true
    end

    it 'has spec/factories directory' do
      expect(Dir.exist?(Rails.root.join('spec/factories'))).to be true
    end

    it 'has spec/services directory' do
      expect(Dir.exist?(Rails.root.join('spec/services'))).to be true
    end
  end
end
```

---

## Success Criteria

Run the tests:
```bash
bundle exec rspec spec/tasks/task_001_spec.rb
```

✅ **Task is complete when all tests pass (green)**

## Files Created/Modified
- `Gemfile` (modified)
- `spec/rails_helper.rb` (modified)
- `app/services/base_service.rb` (new)
- `lib/opensass/configuration.rb` (new)
- `config/initializers/opensass.rb` (new)
- `spec/tasks/task_001_spec.rb` (new)
