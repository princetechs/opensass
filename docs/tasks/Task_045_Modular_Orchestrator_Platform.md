# Task 045: Modular Orchestrator Platform

## Objective
Refactor 1mins from an OpenClaw-specific Rails app with embedded infra control into a portable control plane plus external orchestrator model that can deploy any Dockerizable stack across AWS, Hetzner, Oracle, and future providers.

## Why This Task Exists
Current `opensass` mixes two responsibilities:
1. **Control plane** — users, billing, blog, dashboard, admin, project creation
2. **Execution plane** — Docker lifecycle, SSH, worker placement, cloud instance provisioning, Nginx updates, OpenClaw config rendering

That coupling blocks cheap portable hosting for the web app (Heroku/Railway/Render) and blocks reuse for non-OpenClaw opportunities.

## Target Outcome
After this task series:
- Rails app can run on Heroku / Railway / Render / Fly / any cheap host
- Orchestrator runs on one stable infra box and manages workers remotely
- OpenClaw becomes **plugin/stack #1**, not a hardcoded platform assumption
- Future stacks (PicoClaw, n8n, Flowise, custom Docker apps, internal tools) can be added by defining stack templates and config schemas
- Worker execution can land on AWS, Hetzner, Oracle, or future providers
- Idle cost stays low because no customer workers need to run until a deployment exists

## Prerequisites
- Task 034: Warm Pool & Intent-Based Pre-Provisioning
- Task 041: Hetzner Placement Fix
- Task 042: Provision Resilience
- Task 043: WhatsApp & Discord Channels
- Task 044: Provision Progress UI

## Scope Split

### What stays in Rails control plane
- Users / tenants / subscriptions
- Blog / marketing pages / admin
- Stack catalog
- Deployment requests
- Config forms + validation
- Status dashboard
- Billing/provider/region selection
- Audit history

### What moves behind orchestrator
- Docker lifecycle
- Worker placement and port allocation
- Cloud provider provisioning
- SSH / remote command execution
- Log retrieval
- Terminal access
- Pairing / credentials file management
- Health checks / worker drain / cleanup
- Stack-specific runtime config rendering

## Deliverables
1. **Stack model abstraction** in Rails docs/design
2. **Orchestrator API contract** documented and versioned
3. **New orchestrator repository scaffold**
4. **Migration blueprint** from current OpenClaw-specific code to generic stack system
5. **Backward-compatible implementation phases** so current OpenClaw product keeps working while migration happens

## Proposed Rails Domain Model

### StackType
Catalog entry for deployable products.
- `name`
- `slug`
- `runtime_kind` (`single_container`, `compose`, `service_bundle`)
- `image_reference` (optional for simple stacks)
- `capabilities` JSON (`terminal_access`, `log_access`, `custom_domain`, `persistent_storage`, `pairing_support`, `web_ui`)
- `config_schema` JSON
- `secret_schema` JSON
- `default_plan`
- `status` (`active`, `beta`, `disabled`)

### Deployment
Replaces OpenClaw-centric assumptions in `Project` runtime side.
- belongs_to `project`
- belongs_to `stack_type`
- belongs_to `provider_profile` (optional)
- `status`
- `desired_state`
- `region`
- `size`
- `dedicated` boolean
- `runtime_metadata` JSON
- `endpoint_metadata` JSON
- `health_state`
- `orchestrator_deployment_id`

### DeploymentRevision
Immutable config snapshot sent to orchestrator.
- belongs_to `deployment`
- `config_payload` JSON
- `secret_refs` JSON
- `version`
- `created_by`
- `rollout_status`

### ProviderProfile
Cloud target preset.
- `provider_type` (`aws`, `hetzner`, `oracle`)
- `name`
- `region_defaults`
- `size_catalog`
- `credentials_ref`
- `active`

### WorkerPoolPolicy
Optional policy for placement.
- `sharing_mode` (`shared`, `dedicated`, `burst_shared`)
- `min_warm_workers`
- `max_workers`
- `provider_priority`
- `cost_ceiling_cents`

## Proposed Orchestrator Concepts
- **ProviderAdapter** — AWS / Hetzner / Oracle VM lifecycle
- **WorkerRegistry** — worker inventory + capacity tracking
- **RuntimeAdapter** — docker run / compose / future k8s or nomad
- **StackRenderer** — converts stack schema + config into env/json/yaml/files
- **DeploymentManager** — create/update/start/stop/destroy/reconcile
- **LogService** — logs/exec/terminal streaming
- **HealthService** — polling + self-heal + drain logic

## API Contract (high level)
- `POST /v1/deployments`
- `GET /v1/deployments/:id`
- `POST /v1/deployments/:id/actions/start`
- `POST /v1/deployments/:id/actions/stop`
- `POST /v1/deployments/:id/actions/restart`
- `POST /v1/deployments/:id/actions/reconfigure`
- `DELETE /v1/deployments/:id`
- `GET /v1/deployments/:id/logs`
- `POST /v1/deployments/:id/exec/sessions`
- `GET /v1/deployments/:id/pairings`
- `POST /v1/deployments/:id/pairings/:sender_id/approve`
- `DELETE /v1/deployments/:id/pairings/:sender_id`
- `POST /v1/events` or webhook callback from orchestrator to Rails

## Implementation Phases

### Phase 1 — Contracts + adapters, zero behavior change
- Introduce `StackType` docs + migration plan
- Build `OrchestratorClient` inside Rails
- Document API payloads
- Feature-flag whether actions go direct or via orchestrator

### Phase 2 — OpenClaw pluginization
- Convert current OpenClaw config builder into stack renderer contract
- Move Docker/SSH/cloud code into orchestrator repo
- Keep current UI, billing, and projects intact

### Phase 3 — Web app portability
- Remove Docker socket assumptions from Rails deployment path
- Remove local worker dependency from Rails runtime path
- Replace local Nginx mutation with orchestrator-managed edge updates
- Move Rails to Heroku / Railway / Render

### Phase 4 — Multi-stack support
- Add PicoClaw or another simple stack as stack #2
- Prove platform is generic
- Add stack catalog UI

### Phase 5 — Cost optimization
- Warm pool only when justified
- Scale workers to zero when idle
- Add Oracle / low-cost provider adapter
- Add placement rules based on plan, latency, and cost ceilings

## OpenClaw-Specific Code to Extract
- `Docker::Client`
- `Containers::*`
- `Workers::*`
- `Cloud::*Provider`
- `WebTerminalChannel`
- `Containers::PairingManager`
- `Containers::NginxUpdater`
- OpenClaw runtime config rendering in `Containers::ConfigBuilder`

## Test Cases
- Rails can create/update deployments through an `OrchestratorClient` abstraction without direct Docker access
- OpenClaw deployment still provisions successfully through compatibility layer
- A second non-OpenClaw stack can be defined without changing Rails provisioning flow
- Deployment logs and terminal access work through orchestrator API
- Rails app boot/deploy succeeds without Docker socket or local worker assumptions
- Multi-cloud provider preference can be controlled by policy instead of hardcoded AWS assumptions

## Success Criteria
- Documented control-plane vs orchestrator boundary
- New orchestrator repo scaffold exists
- Rails repo contains migration blueprint + API contract references
- A clear path exists to move web app to Heroku/Railway/Render without losing current customer functionality
- OpenClaw is redefined as stack plugin #1, not platform identity
