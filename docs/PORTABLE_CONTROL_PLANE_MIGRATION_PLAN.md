# Portable Control Plane + Orchestrator Migration Plan

## Recommendation

Do **not** rewrite opensass in one shot.

Split it into three layers:

1. **Control plane** — Rails app for users, billing, projects, config, desired state, UI/API
2. **Orchestrator** — worker/runtime lifecycle service that provisions nodes and manages deployments
3. **Workers** — Docker hosts that actually run workloads

Fastest safe path:

- extract interfaces first
- move execution behind those interfaces
- split orchestrator into a separate service/process
- abstract routing
- add more clouds only after contracts are stable

---

## Why this migration is needed

Today opensass mixes product logic with infrastructure execution:

- Rails chooses placement
- Rails provisions servers over SSH
- Rails runs Docker lifecycle commands
- Rails mutates Nginx routing directly
- stack-specific runtime logic is hardcoded in app services

That works for the current OpenClaw product, but it blocks portability to hosts like **Render / Railway / Heroku**, because those are fine for the **control plane** and bad for privileged Docker + SSH orchestration.

---

## Target architecture

## A. Control plane (Rails)

Keep in Rails:

- auth, tenants, projects, plans, billing
- API key/config storage
- desired state
- orchestration requests/jobs
- project status/events/audit trail
- domain and routing metadata
- UI + API

Add these concepts:

- `StackType` — pluggable runtime definition
- `Deployment` — one deployed revision of a project
- `RuntimeInstance` or `Container` under a deployment
- `OrchestrationTask` — async provision/start/stop/reconfigure/destroy request
- `RouteEndpoint` — hostname → upstream mapping metadata

## B. Orchestrator

A separate service/process that:

- consumes orchestration tasks from control plane
- provisions workers
- deploys/starts/stops/destroys workloads
- updates health/status back to Rails
- owns SSH / Docker / worker lifecycle logic

Phase 1 can still be Ruby. Don’t do a language rewrite yet.

## C. Workers

Workers stay simple:

- Docker host
- cached runtime images
- small bootstrap/agent only
- no billing logic
- no tenant logic

---

## Core abstractions to introduce first

### 1. Stack plugin model

Replace `project.agent_stack` branching with a registry:

- `Stacks::OpenClaw`
- `Stacks::Hermes`
- later `Stacks::N8n`, `Stacks::Langfuse`, etc.

Each stack plugin should define:

- key / label
- runtime kind
- image
- command
- internal port
- data mount path
- config schema
- capabilities
- validation rules
- runtime config builder
- healthcheck behavior
- URL capabilities

### 2. Deployment provider

Create deploy adapters:

- `DeployProviders::DockerSingle` first
- later `DockerCompose`
- later `Kubernetes` only if truly needed

Interface should cover:

- `deploy`
- `update_config`
- `start`
- `stop`
- `destroy`
- `logs`
- `health`

### 3. Compute provider

Current `CloudProvider` should become a cleaner compute abstraction:

- AWS
- Hetzner
- Oracle later

Keep worker inventory in Rails, but move actual lifecycle execution behind a provider driver.

### 4. Routing provider

Nginx hardcoding needs a boundary too.

Start with:

- `RoutingProviders::LocalNginx`

Later possible:

- `CloudflareTunnel`
- `Traefik`
- external ingress controller

---

## Migration phases

## Phase 0 — Stabilize current product

Goal: preserve current OpenClaw business while preparing extraction.

Ship:

- keep existing provisioning path working
- document current stack/runtime assumptions
- add feature flags for new orchestration path
- stop adding new hardcoded `if hermes/openclaw` branches where possible

Backward compatibility:

- all existing OpenClaw projects continue to use current flow
- no customer-visible routing/provider changes yet

Success milestone:

- current product still deploys normally
- architecture work begins without breaking revenue path

---

## Phase 1 — Extract interfaces inside the monolith

Goal: isolate execution from business logic without moving processes yet.

Build:

- `Stacks::*` plugin registry
- `DeployProviders::*` interface
- `ComputeProviders::*` interface
- `RoutingProviders::*` interface
- `Orchestrators::DeploymentOrchestrator`

Refactor current services to call interfaces instead of inlining SSH/Docker/Nginx behavior.

Keep implementation backed by today’s code:

- Docker single-container deployer
- AWS/Hetzner compute drivers
- local Nginx routing driver

Backward compatibility:

- new orchestration layer wraps old code paths
- job entrypoints stay the same

What can ship first:

- stack plugin registry for OpenClaw + Hermes
- deployment orchestrator calling current deployer

Success milestone:

- Rails still runs everything, but boundaries are explicit

---

## Phase 2 — Introduce first-class Deployment model

Goal: stop treating `Project` as the runtime object.

Add:

- `deployments` table
- `deployment_id` on containers/runtime instances
- deployment status lifecycle
- deployment events log

Recommended minimal approach:

- keep `containers` table for now
- add `deployment_id`
- let `project` point to current deployment

Backward compatibility:

- old UI can still show one “project status” by reading latest deployment
- API can still return top-level status while using deployment internally

Success milestone:

- runtime history exists
- future multi-revision or redeploy logic becomes sane

---

## Phase 3 — Split orchestrator into separate process/service

Goal: make Rails portable to managed app hosts.

Move out of web app:

- SSH execution
n- Docker lifecycle
- worker provisioning
- warm pool management
- drain/reap logic
- active health reconciliation

Rails should now:

- create orchestration tasks
- store desired state
- show status
- receive updates/webhooks from orchestrator

Orchestrator should:

- poll/consume tasks
- execute provider/deploy/routing actions
- report progress and state back

Backward compatibility:

- keep a local fallback mode during rollout
- one feature flag can decide: embedded orchestrator vs remote orchestrator

Success milestone:

- Rails can run on Render/Railway/Heroku-style host
- privileged infra logic is no longer tied to app host

---

## Phase 4 — Abstract routing properly

Goal: eliminate local-box Nginx dependency as a platform assumption.

Build:

- routing provider contract
- route registration lifecycle
- route health sync

First adapter:

- existing local Nginx

Later adapters:

- external reverse proxy
- cloud-managed edge/router

Backward compatibility:

- existing Nginx path remains default until new provider is proven

Success milestone:

- control plane and orchestrator no longer assume same machine as router

---

## Phase 5 — Add more providers/clouds safely

Goal: prove multi-cloud without trashing reliability.

Order:

1. **Hetzner + AWS** as primary supported pair
2. harden provider contract
3. add **Oracle** last

Why Oracle last:

- cheap/free-ish capacity is attractive
- reliability, quotas, and operational weirdness can bite
- don’t let the cheapest option become the core dependency before contracts are stable

Success milestone:

- placement can target multiple compute providers through one interface
- failures remain isolated to provider adapters

---

## Hosting implications

## Heroku

Good for:

- control plane only

Bad for:

- Docker socket access
- SSH-driven orchestration
- co-located routing management

Verdict:

- viable only **after** orchestrator is split out
- not a good place to keep current architecture intact

## Railway

Good for:

- quick Rails hosting
- internal services
- prototypes

Bad for:

- long-term privileged orchestration assumptions
- strong guarantees around custom infra behavior

Verdict:

- decent for control plane once orchestration is externalized
- not the place to keep direct worker management logic in-app

## Render

Good for:

- Rails control plane
- background jobs
- stable managed hosting

Bad for:

- same privileged infra constraints as the others

Verdict:

- strongest near-term candidate for control plane hosting
- pair with a dedicated orchestrator VM/service

---

## Recommended production shape

Near-term best setup:

- **Render** (or similar managed host) for Rails control plane
- **dedicated VM** for orchestrator
- **Hetzner-first worker pool** for cost efficiency
- **AWS fallback/overflow** for resilience and regional flexibility
- **Oracle experimental capacity only** until proven in production

This is the cleanest practical setup with sane cost control.

---

## Backward compatibility strategy

Keep migrations boring.

Rules:

- preserve existing OpenClaw deploy flow while new abstractions land
- use feature flags for orchestrator routing/provider paths
- migrate one stack first: OpenClaw
- keep Hermes working through the same contracts before adding a third stack
- don’t change database semantics and runtime semantics in the same release if you can avoid it

Recommended toggles:

- `embedded_orchestrator_enabled`
- `remote_orchestrator_enabled`
- `routing_provider`
- `deploy_provider`
- `stack_registry_enabled`

---

## Ship order that preserves current product

### Safe first ships

1. stack registry for OpenClaw + Hermes
2. orchestrator service object in Rails
3. deploy/provider/routing interfaces wrapping current code
4. deployment table + project → current deployment mapping

### Then

5. separate orchestrator process
6. routing provider abstraction
7. provider expansion
8. third non-agent stack as proof the architecture is real

If a third stack can be added without spraying conditionals everywhere, the migration is working.

---

## Things not to do yet

- don’t rewrite in a new language first
- don’t introduce Kubernetes just to feel enterprise
- don’t add Oracle before AWS/Hetzner provider contracts are stable
- don’t replace everything at once
- don’t keep growing stack-specific logic inside Rails models/controllers

---

## Sharp recommendation

The best minimal-risk path is:

1. keep Rails as control plane
2. extract orchestration behind interfaces inside the current repo
3. split orchestrator into its own process/service
4. abstract routing
5. keep **Hetzner default**, **AWS fallback**, **Oracle experimental**
6. host control plane on **Render or similar** once Docker/SSH logic is gone from the app host

That gets you portability **without killing the current OpenClaw product**.
