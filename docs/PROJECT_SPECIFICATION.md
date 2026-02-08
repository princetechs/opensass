# OpenClawSaaS - Multi-Tenant OpenClaw Platform

## 🎯 Project Vision

A **SaaS platform** where users can sign up, create projects, and launch their own private **OpenClaw instances** via Docker. Each tenant gets an isolated OpenClaw environment accessible via a unique subdomain, with centralized billing, authentication, and management.

---

## 📋 Executive Summary

### What is OpenClaw?
OpenClaw is an AI agent platform with a gateway architecture that:
- Connects to multiple AI providers (OpenAI, Anthropic, OpenRouter, etc.)
- Provides WebChat interface for AI conversations
- Supports agent sandboxing with Docker containers
- Exposes WebSocket API for real-time communication
- Can be deployed via Docker Compose

### What We're Building
A Rails-based multi-tenant SaaS that:
1. **User Management**: Sign up, login, profile management
2. **Project/Tenant Creation**: Each project = isolated OpenClaw instance
3. **Docker Orchestration**: Programmatically spin up OpenClaw containers per tenant
4. **Subdomain Routing**: `{project-name}.openclaw-saas.com` → user's OpenClaw instance
5. **Unified Authentication**: SSO from Rails app to OpenClaw WebChat
6. **API Key Management**: Users can configure their own LLM API keys
7. **Resource Management**: Monitor usage, enforce limits, handle scaling

---

## 🏗️ Architecture Overview

```
┌─────────────────────────────────────────────────────────────────────────────┐
│                           OpenClawSaaS Platform                              │
├─────────────────────────────────────────────────────────────────────────────┤
│                                                                              │
│  ┌───────────────────┐    ┌───────────────────┐    ┌───────────────────┐   │
│  │   Rails App       │    │   Nginx/Traefik   │    │   Docker Engine   │   │
│  │   (Main Platform) │◄──►│   (Reverse Proxy) │◄──►│   Host            │   │
│  └───────────────────┘    └───────────────────┘    └───────────────────┘   │
│           │                        │                        │               │
│           │                        │                        │               │
│           ▼                        ▼                        ▼               │
│  ┌───────────────────┐    ┌───────────────────┐    ┌───────────────────┐   │
│  │   PostgreSQL      │    │   Redis           │    │   Container       │   │
│  │   (Multi-tenant)  │    │   (Sessions/Cache)│    │   Registry        │   │
│  └───────────────────┘    └───────────────────┘    └───────────────────┘   │
│                                                                              │
└─────────────────────────────────────────────────────────────────────────────┘
                                     │
                                     ▼
        ┌────────────────────────────────────────────────────────────┐
        │                  Per-Tenant Containers                      │
        │                                                              │
        │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
        │  │ tenant-acme  │  │ tenant-foo   │  │ tenant-bar   │      │
        │  │ OpenClaw     │  │ OpenClaw     │  │ OpenClaw     │      │
        │  │ Gateway      │  │ Gateway      │  │ Gateway      │      │
        │  │ Port: 18789  │  │ Port: 18790  │  │ Port: 18791  │      │
        │  └──────────────┘  └──────────────┘  └──────────────┘      │
        │        │                 │                 │                │
        │        ▼                 ▼                 ▼                │
        │  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
        │  │ acme.app.com │  │ foo.app.com  │  │ bar.app.com  │      │
        │  │ WebChat UI   │  │ WebChat UI   │  │ WebChat UI   │      │
        │  └──────────────┘  └──────────────┘  └──────────────┘      │
        │                                                              │
        └────────────────────────────────────────────────────────────┘
```

---

## 🔧 Technical Stack

### Core Framework
| Component | Technology | Purpose |
|-----------|------------|---------|
| **Backend** | Rails 8.0.4 | Main application framework |
| **Multi-tenancy** | `acts_as_tenant` gem | Database-level tenant isolation |
| **Authentication** | Devise + JWT | User auth + API token generation |
| **Background Jobs** | SolidQueue (Rails 8) | Async container management |
| **Database** | PostgreSQL | Production-grade, multi-tenant |
| **Caching** | Redis | Sessions, caching, real-time features |
| **Container Orchestration** | Docker API (docker-api gem) | Programmatic container management |

### Container Management
| Component | Technology | Purpose |
|-----------|------------|---------|
| **OpenClaw Image** | `ghcr.io/openclaw/openclaw:latest` | Pre-built OpenClaw container |
| **Dynamic Ports** | Port pool management | Unique port per tenant |
| **Volume Mounts** | Named Docker volumes | Persistent tenant data |
| **Reverse Proxy** | Traefik or nginx-proxy | Dynamic subdomain routing |

### Infrastructure (Production)
| Component | Technology | Purpose |
|-----------|------------|---------|
| **Deployment** | Kamal (Rails 8 default) | Container orchestration |
| **Domain Routing** | Wildcard DNS + Dynamic proxy | `*.openclaw-saas.com` |
| **SSL** | Let's Encrypt (auto) | HTTPS for all subdomains |
| **Monitoring** | Prometheus + Grafana | Container health monitoring |

---

## 📊 Data Models

### Core Entities

```ruby
# User - Platform users
class User
  has_many :tenants
  has_many :projects, through: :tenants
  
  # Authentication
  :email, :encrypted_password
  :first_name, :last_name
  :confirmed_at, :last_sign_in_at
end

# Tenant - The multi-tenancy unit (organization)
class Tenant
  has_many :users, through: :tenant_memberships
  has_one :project
  has_many :api_keys
  has_many :usage_records
  
  :name           # Organization name
  :subdomain      # Unique subdomain (e.g., "acme" → acme.app.com)
  :plan           # subscription tier
  :settings       # JSONB for tenant settings
end

# Project - Represents an OpenClaw instance
class Project
  belongs_to :tenant
  has_one :container_instance
  has_many :llm_configurations
  
  :name               # Display name
  :description        # Project description
  :status             # pending | provisioning | running | stopped | error
  :gateway_token      # OpenClaw gateway auth token (encrypted)
  :settings           # JSONB for OpenClaw config overrides
end

# ContainerInstance - Docker container tracking
class ContainerInstance
  belongs_to :project
  
  :container_id       # Docker container ID
  :container_name     # Docker container name
  :image_tag          # OpenClaw image version
  :port               # Allocated host port
  :status             # created | running | stopped | removed
  :started_at         # Last start time
  :stopped_at         # Last stop time
  :health_status      # healthy | unhealthy | unknown
  :resource_usage     # JSONB: {cpu: %, memory: %, disk: mb}
end

# LLMConfiguration - API keys for LLM providers (project-level)
class LLMConfiguration
  belongs_to :project
  
  :provider           # openai | anthropic | openrouter | etc.
  :api_key            # Encrypted API key
  :model_name         # Default model (e.g., "gpt-4o")
  :is_primary         # Primary provider flag
  :settings           # JSONB for provider-specific settings
end

# UserApiKey - API keys for LLM providers (user-level, takes precedence)
class UserApiKey
  belongs_to :user
  
  :provider           # openai | anthropic | google | azure | bedrock
  :api_key            # Encrypted API key
  :name               # User-friendly name for the key
  :enabled            # Whether key is active
end

# UsageRecord - Track usage for billing
class UsageRecord
  belongs_to :tenant
  
  :period_start       # Billing period start
  :period_end         # Billing period end
  :container_hours    # Total container uptime hours
  :api_calls          # Number of API calls
  :storage_mb         # Storage used in MB
  :details            # JSONB for detailed breakdown
end

# APIKey - For programmatic access
class APIKey
  belongs_to :tenant
  belongs_to :user
  
  :name               # Key name/description
  :key_digest         # Hashed API key
  :last_used_at       
  :expires_at
  :scopes             # Array of permitted scopes
end
```

### Database Schema Visualization

```
┌─────────────┐     ┌─────────────┐     ┌──────────────────┐
│   users     │──┐  │   tenants   │     │     projects     │
├─────────────┤  │  ├─────────────┤     ├──────────────────┤
│ id          │  │  │ id          │◄────│ tenant_id        │
│ email       │  │  │ name        │     │ name             │
│ password    │  │  │ subdomain   │     │ status           │
│ ...         │  │  │ plan        │     │ gateway_token    │
└─────────────┘  │  │ settings    │     │ settings         │
                 │  └─────────────┘     └──────────────────┘
                 │         │                    │
                 │         │                    │
                 ▼         ▼                    ▼
          ┌─────────────────────┐     ┌──────────────────────┐
          │ tenant_memberships  │     │ container_instances  │
          ├─────────────────────┤     ├──────────────────────┤
          │ user_id             │     │ project_id           │
          │ tenant_id           │     │ container_id         │
          │ role                │     │ port                 │
          └─────────────────────┘     │ status               │
                                      │ health_status        │
                                      └──────────────────────┘

          ┌──────────────────┐        ┌──────────────────────┐
          │ llm_configurations│        │    usage_records     │
          ├──────────────────┤        ├──────────────────────┤
          │ project_id       │        │ tenant_id            │
          │ provider         │        │ period_start         │
          │ api_key (enc)    │        │ container_hours      │
          │ model_name       │        │ api_calls            │
          └──────────────────┘        └──────────────────────┘
```

---

## 🔐 Authentication & Security

### Authentication Flow

```
1. User Registration/Login
   ├── Standard email/password via Devise
   ├── Email verification required
   └── Optional: OAuth providers (Google, GitHub)

2. Platform Access
   ├── Session-based for web UI
   └── JWT tokens for API access

3. OpenClaw WebChat Access
   ├── User accesses {subdomain}.openclaw-saas.com
   ├── Nginx proxy checks Rails app for session
   ├── Rails validates user belongs to tenant
   ├── Proxy passes request with gateway token
   └── WebChat authenticates via gateway token
```

### Security Considerations

| Concern | Solution |
|---------|----------|
| **API Key Storage** | Encrypted at rest (ActiveRecord Encryption) |
| **Tenant Isolation** | Separate Docker networks per tenant |
| **Gateway Tokens** | Generated per-instance, rotatable |
| **Rate Limiting** | Per-tenant API rate limits |
| **Container Limits** | Resource quotas (CPU, memory, storage) |

---

## 🚀 Key Features

### Phase 1: MVP (4-6 weeks)

#### 1.1 User Management
- [ ] User registration with email verification
- [ ] Login/logout with session management
- [ ] Password reset flow
- [ ] Basic profile management

#### 1.2 Project Management
- [ ] Create new project (triggers container provisioning)
- [ ] Start/stop project containers
- [ ] View project status and health
- [ ] Delete project (cleanup container)

#### 1.3 Container Orchestration
- [ ] Docker API integration for container lifecycle
- [ ] Dynamic port allocation
- [ ] Container health monitoring
- [ ] Automatic restart on failure

#### 1.4 Subdomain Routing
- [ ] Wildcard DNS configuration
- [ ] Nginx/Traefik reverse proxy setup
- [ ] Request routing to correct container
- [ ] Request routing to correct container
- [ ] SSL termination

#### 1.5 Interactive Access
- [ ] **Web Terminal**: Browser-based shell access to containers (xterm.js + ActionCable)
- [ ] **SSH Access**: Direct SSH connection info for advanced users (optional)

#### 1.6 Basic LLM Configuration
- [ ] Add/manage LLM API keys
- [ ] Support for major providers (OpenAI, Anthropic)
- [ ] Secure key storage

### Phase 2: Enhanced Features (4-6 weeks)

#### 2.1 Team Management
- [ ] Invite team members to tenant
- [ ] Role-based access (admin, member)
- [ ] Remove/manage team members

#### 2.2 Usage & Billing
- [ ] Track container uptime
- [ ] Usage dashboard
- [ ] Stripe integration for billing
- [ ] Subscription plans (free, pro, enterprise)

#### 2.3 Advanced Container Management
- [ ] Custom Docker image tags (version selection)
- [ ] Container logs viewing
- [ ] Resource usage monitoring
- [ ] Auto-scaling based on usage

#### 2.4 OpenClaw Configuration
- [ ] Agent configuration interface
- [ ] Custom system prompts
- [ ] Tool enable/disable settings
- [ ] Sandbox configuration

### Phase 3: Enterprise Features (6-8 weeks)

#### 3.1 Advanced Security
- [ ] SSO integration (SAML, OIDC)
- [ ] Audit logging
- [ ] IP allowlisting
- [ ] Custom domains per tenant

#### 3.2 White-labeling
- [ ] Custom branding options
- [ ] Custom domain mapping
- [ ] Branded email templates

#### 3.3 API & Integrations
- [ ] Public API for programmatic access
- [ ] Webhook notifications
- [ ] Integration marketplace

---

## 🛠️ Implementation Details

### Docker Container Management Service

```ruby
# app/services/container_manager.rb
class ContainerManager
  def initialize(project)
    @project = project
    @docker = Docker::Connection.new('unix:///var/run/docker.sock', {})
  end

  def create_container
    # Generate unique port and token
    port = PortAllocator.allocate
    token = SecureRandom.hex(32)
    
    # Create container with OpenClaw image
    container = Docker::Container.create(
      'Image' => 'ghcr.io/openclaw/openclaw:latest',
      'name' => "openclaw-#{@project.tenant.subdomain}",
      'Env' => build_env_vars(token),
      'HostConfig' => {
        'PortBindings' => { '18789/tcp' => [{ 'HostPort' => port.to_s }] },
        'Binds' => ["openclaw-#{@project.id}-data:/home/node/.openclaw"],
        'Memory' => 1.gigabyte,
        'NanoCpus' => 1_000_000_000  # 1 CPU
      }
    )
    
    # Persist container info
    @project.create_container_instance!(
      container_id: container.id,
      container_name: container.info['Name'],
      port: port,
      status: 'created'
    )
    
    container
  end

  def start_container
    container = Docker::Container.get(@project.container_instance.container_id)
    container.start
    @project.container_instance.update!(status: 'running', started_at: Time.current)
  end

  def stop_container
    container = Docker::Container.get(@project.container_instance.container_id)
    container.stop
    @project.container_instance.update!(status: 'stopped', stopped_at: Time.current)
  end

  private

  def build_env_vars(token)
    [
      "OPENCLAW_GATEWAY_TOKEN=#{token}",
      "OPENCLAW_GATEWAY_HOST=0.0.0.0",
      "OPENCLAW_GATEWAY_PORT=18789",
      # LLM API keys from project configuration
      *llm_env_vars
    ]
  end

  def llm_env_vars
    @project.llm_configurations.map do |config|
      "#{config.provider.upcase}_API_KEY=#{config.api_key}"
    end
  end
end
```

### Subdomain Routing (Nginx Configuration)

```nginx
# nginx/templates/default.conf.template
server {
    listen 80;
    listen 443 ssl;
    server_name *.openclaw-saas.com;

    ssl_certificate /etc/letsencrypt/live/openclaw-saas.com/fullchain.pem;
    ssl_certificate_key /etc/letsencrypt/live/openclaw-saas.com/privkey.pem;

    # Extract subdomain
    set $subdomain "";
    if ($host ~* ^([^.]+)\.openclaw-saas\.com$) {
        set $subdomain $1;
    }

    # Main app (no subdomain or www)
    location / {
        if ($subdomain = "") {
            proxy_pass http://rails-app:3000;
            break;
        }

        # Verify tenant access via Rails app
        auth_request /auth/verify;
        auth_request_set $upstream_port $upstream_http_x_container_port;
        auth_request_set $gateway_token $upstream_http_x_gateway_token;

        # Proxy to tenant's OpenClaw container
        proxy_pass http://host.docker.internal:$upstream_port;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header X-Gateway-Token $gateway_token;
    }

    # Internal auth endpoint
    location = /auth/verify {
        internal;
        proxy_pass http://rails-app:3000/api/v1/auth/verify_subdomain;
        proxy_pass_request_body off;
        proxy_set_header Content-Length "";
        proxy_set_header X-Original-Host $host;
        proxy_set_header X-Original-URI $request_uri;
        proxy_set_header Cookie $http_cookie;
    }
}
```

### Multi-Tenancy Setup with acts_as_tenant

```ruby
# config/initializers/acts_as_tenant.rb
ActsAsTenant.configure do |config|
  config.require_tenant = true
end

# app/controllers/application_controller.rb
class ApplicationController < ActionController::Base
  set_current_tenant_through_filter
  before_action :set_tenant

  private

  def set_tenant
    if request.subdomain.present? && request.subdomain != 'www'
      current_tenant = Tenant.find_by(subdomain: request.subdomain)
      set_current_tenant(current_tenant)
    end
  end
end

# app/models/project.rb
class Project < ApplicationRecord
  acts_as_tenant(:tenant)
  # ... rest of model
end
```

---

## 📁 Key Gems to Add

```ruby
# Gemfile additions

# Multi-tenancy
gem 'acts_as_tenant'

# Authentication
gem 'devise'
gem 'devise-jwt'  # For API authentication

# Docker API
gem 'docker-api'

# Background job processing (already included in Rails 8)
# gem 'solid_queue'

# State machine for container status
gem 'aasm'

# Encrypted credentials for API keys
# (Rails 8 has built-in encryption)

# Production database
gem 'pg'

# API serialization
gem 'jsonapi-serializer'

# Rate limiting
gem 'rack-attack'

# Admin dashboard (optional)
gem 'activeadmin'

# Billing (Phase 2)
gem 'stripe'

# Health monitoring
gem 'health_check'
```

---

## 🌐 Environment Configuration

### Required Environment Variables

```bash
# Database
DATABASE_URL=postgres://user:pass@host:5432/opensass_production

# Redis
REDIS_URL=redis://localhost:6379/0

# Docker
DOCKER_HOST=unix:///var/run/docker.sock

# OpenClaw
OPENCLAW_IMAGE=ghcr.io/openclaw/openclaw:latest
OPENCLAW_PORT_RANGE_START=19000
OPENCLAW_PORT_RANGE_END=20000

# Domain
APP_DOMAIN=openclaw-saas.com
WILDCARD_SSL_CERT=/path/to/cert
WILDCARD_SSL_KEY=/path/to/key

# Email
SMTP_HOST=smtp.example.com
SMTP_PORT=587
SMTP_USER=apikey
SMTP_PASSWORD=secret

# Rails secrets
SECRET_KEY_BASE=xxx
RAILS_MASTER_KEY=xxx

# Stripe (Phase 2)
STRIPE_PUBLISHABLE_KEY=pk_xxx
STRIPE_SECRET_KEY=sk_xxx
STRIPE_WEBHOOK_SECRET=whsec_xxx
```

---

## 📈 Scaling Considerations

### Horizontal Scaling Strategy

1. **Rails Application**
   - Stateless design
   - Session storage in Redis
   - Multiple Puma workers behind load balancer

2. **Container Hosts**
   - Multiple Docker hosts for container distribution
   - Container placement algorithm based on resource availability
   - Kubernetes migration path for large scale

3. **Database**
   - PostgreSQL with read replicas
   - Connection pooling (PgBouncer)
   - Tenant data sharding (if needed)

4. **Container Limits per Host**
   - ~50-100 lightweight containers per host
   - Resource quotas enforced per container
   - Auto-scaling of container hosts

---

## 🧪 Testing Strategy

### Test Categories

1. **Unit Tests**
   - Model validations
   - Service object logic
   - Container manager operations (mocked)

2. **Integration Tests**
   - User flows (registration, project creation)
   - API endpoints
   - Multi-tenant isolation

3. **System Tests**
   - Full user journeys
   - WebChat access flows

4. **Container Tests**
   - Docker container lifecycle
   - Health check verification
   - Port allocation

---

## 📋 Implementation Roadmap

### Week 1-2: Foundation
- [ ] Set up PostgreSQL
- [ ] Install and configure multi-tenancy (acts_as_tenant)
- [ ] Add Devise for authentication
- [ ] Create core models (User, Tenant, Project)
- [ ] Basic UI scaffolding

### Week 3-4: Container Management
- [ ] Docker API integration
- [ ] Container lifecycle management (create, start, stop, remove)
- [ ] Port allocation service
- [ ] Health monitoring background job

### Week 5-6: Routing & Access
- [ ] Nginx reverse proxy configuration
- [ ] Subdomain routing
- [ ] Session-based authentication for WebChat access
- [ ] Gateway token management

### Week 7-8: LLM & Dashboard
- [ ] LLM configuration UI
- [ ] Encrypted API key storage
- [ ] Project dashboard
- [ ] Container status monitoring UI

### Week 9-10: Polish & Deploy
- [ ] Error handling & edge cases
- [ ] Logging & monitoring
- [ ] Production deployment (Kamal)
- [ ] Documentation

---

## ❓ Open Questions / Decisions Needed

1. **Multi-tenancy Strategy**: 
   - Shared database with tenant_id scoping (recommended for MVP)?
   - Or separate schemas per tenant (more isolation, complex)?

2. **Container Orchestration**:
   - Direct Docker API (simpler, limited scale)?
   - Docker Swarm (medium complexity)?
   - Kubernetes (complex, best for large scale)?

3. **Subdomain vs Paths**:
   - `acme.openclaw-saas.com` (recommended, cleaner)?
   - `openclaw-saas.com/acme` (simpler SSL, less elegant)?

4. **LLM Key Management**:
   - Users provide their own API keys?
   - Platform provides pooled API access (adds billing complexity)?
   - Both options?

5. **Free Tier**:
   - Time-limited trial?
   - Resource-limited always-free tier?
   - No free tier (paid only)?

---

## 🎯 Success Metrics

1. **Technical**
   - Container startup time < 30 seconds
   - 99.9% uptime for SaaS platform
   - < 100ms latency overhead for proxy

2. **Business**
   - User signup conversion
   - Tenant retention rate
   - Container utilization efficiency

---

## Next Steps

1. **Review and Approve** this specification
2. **Clarify** any open questions above
3. **Start implementation** with Phase 1 MVP

---

*Document Version: 1.0*
*Last Updated: February 5, 2026*
