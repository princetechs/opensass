# Task 020: Production Deployment Config

## Objective
Configure production deployment with Kamal.

## Prerequisites
- All previous tasks completed

## Steps

### 1. Create Dockerfile
```dockerfile
FROM ruby:3.3-slim

RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y \
    build-essential curl libpq-dev nodejs npm && \
    rm -rf /var/lib/apt/lists/*

WORKDIR /rails

COPY Gemfile Gemfile.lock ./
RUN bundle install --without development test

COPY . .
RUN bundle exec rails assets:precompile

ENV RAILS_ENV=production
ENV RAILS_LOG_TO_STDOUT=true

EXPOSE 3000
CMD ["./bin/rails", "server", "-b", "0.0.0.0"]
```

### 2. Create Kamal config (`config/deploy.yml`)
```yaml
service: opensass

image: your-registry/opensass

servers:
  web:
    hosts:
      - your-server-ip
    labels:
      traefik.http.routers.opensass.entrypoints: websecure
      traefik.http.routers.opensass.rule: Host(`your-domain.com`)
      traefik.http.routers.opensass.tls.certresolver: letsencrypt
  job:
    hosts:
      - your-server-ip
    cmd: bin/jobs

registry:
  server: ghcr.io
  username: 
    - KAMAL_REGISTRY_USERNAME
  password:
    - KAMAL_REGISTRY_PASSWORD

env:
  clear:
    RAILS_ENV: production
    RAILS_LOG_TO_STDOUT: true
  secret:
    - RAILS_MASTER_KEY
    - DATABASE_URL
    - REDIS_URL

volumes:
  - /var/run/docker.sock:/var/run/docker.sock

accessories:
  db:
    image: postgres:16
    host: your-server-ip
    port: 5432
    env:
      secret:
        - POSTGRES_PASSWORD
    directories:
      - data:/var/lib/postgresql/data
  
  redis:
    image: redis:7
    host: your-server-ip
    port: 6379

traefik:
  options:
    publish:
      - "443:443"
    volume:
      - "/letsencrypt:/letsencrypt"
  args:
    entryPoints.websecure.address: ":443"
    certificatesResolvers.letsencrypt.acme.email: "admin@your-domain.com"
    certificatesResolvers.letsencrypt.acme.storage: "/letsencrypt/acme.json"
    certificatesResolvers.letsencrypt.acme.httpchallenge.entrypoint: "web"
```

### 3. Create production environment config (`config/environments/production.rb` additions)
```ruby
# Add to production.rb
config.force_ssl = true
config.assume_ssl = true

# Logging
config.log_level = ENV.fetch("RAILS_LOG_LEVEL", "info")
config.log_tags = [:request_id]

# Active Job
config.active_job.queue_adapter = :solid_queue
```

### 4. Create health check endpoint (`app/controllers/health_controller.rb`)
```ruby
class HealthController < ApplicationController
  skip_before_action :authenticate_user!

  def check
    checks = {
      database: database_connected?,
      redis: redis_connected?,
      docker: docker_connected?
    }

    status = checks.values.all? ? :ok : :service_unavailable

    render json: {
      status: status == :ok ? 'healthy' : 'unhealthy',
      checks: checks,
      timestamp: Time.current.iso8601
    }, status: status
  end

  private

  def database_connected?
    ActiveRecord::Base.connection.execute('SELECT 1')
    true
  rescue
    false
  end

  def redis_connected?
    Redis.new.ping == 'PONG'
  rescue
    false
  end

  def docker_connected?
    Docker::Client.instance.image_exists?('alpine')
    true
  rescue
    false
  end
end
```

### 5. Add route
```ruby
get 'health', to: 'health#check'
```

## Test Cases (`spec/tasks/task_020_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 020: Production Config', type: :task do
  describe 'Dockerfile' do
    it 'exists' do
      expect(File.exist?(Rails.root.join('Dockerfile'))).to be true
    end
  end

  describe 'Kamal config' do
    it 'exists' do
      expect(File.exist?(Rails.root.join('config/deploy.yml'))).to be true
    end
  end

  describe 'Health endpoint' do
    it 'returns health status' do
      # Mock external services
      allow(ActiveRecord::Base.connection).to receive(:execute).and_return(true)
      allow_any_instance_of(Redis).to receive(:ping).and_return('PONG')
      
      client = instance_double(Docker::Client)
      allow(Docker::Client).to receive(:instance).and_return(client)
      allow(client).to receive(:image_exists?).and_return(true)

      get '/health'
      
      expect(response).to have_http_status(:ok)
      json = JSON.parse(response.body)
      expect(json['status']).to eq('healthy')
    end
  end

  describe 'Production environment' do
    it 'has queue adapter configured' do
      # Check that SolidQueue is available
      expect(defined?(SolidQueue)).to be_truthy
    end
  end
end
```

## Deployment Commands
```bash
# Initial setup
kamal setup

# Deploy
kamal deploy

# View logs
kamal logs

# Run console
kamal console

# Rollback
kamal rollback
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_020_spec.rb
```
✅ All tests pass

---

## 🎉 Project Complete!

After completing all 20 tasks, you should have:
- ✅ User authentication with Devise
- ✅ Multi-tenant data isolation
- ✅ Project & container management
- ✅ Docker API integration
- ✅ REST API with token auth
- ✅ Background job processing
- ✅ Health monitoring
- ✅ Production-ready deployment config
