# stack-orchestrator

Portable orchestrator for 1mins-style control planes.

This service is the execution plane for deployable stack products:
- OpenClaw
- PicoClaw
- any Dockerizable single-container app
- multi-container compose bundles
- future non-AI Docker services

## Purpose
Keep the web app cheap and portable.

The control plane (Rails app) should be able to run on Heroku, Railway, Render, or any cheap app host.
This orchestrator stays on infra you control and handles:
- provider API calls (AWS / Hetzner / Oracle / future)
- worker node lifecycle
- Docker runtime lifecycle
- deployment config rendering
- logs / terminal / health / cleanup
- cost-aware placement and scaling

## Core ideas
- **Control plane**: billing, users, blog, dashboard, stack catalog, deployment requests
- **Orchestrator**: deploy/start/stop/restart/destroy/reconcile
- **Stack definitions**: plugin-style templates describing how to run each app
- **Provider adapters**: create/stop/destroy VMs on multiple clouds
- **Runtime adapters**: docker run, docker compose, later k8s/nomad if needed

## Environment
- `ORCHESTRATOR_API_TOKEN` — bearer token expected from the control plane
- `DEPLOYMENT_STORE_PATH` — optional path for the JSON deployment store (defaults to `storage/deployments.json`)
- `WORKER_STORE_PATH` — optional path for worker inventory state (defaults to `storage/workers.json`)
- `ORCHESTRATOR_ENABLE_REMOTE_PROVISIONING=true` — enables cloud worker provisioning + remote Docker runtime
- `ORCHESTRATOR_CLOUD_PROVIDERS_JSON` or `ORCHESTRATOR_CLOUD_PROVIDERS_FILE` — provider config map keyed by `hetzner` / `aws`

## Repo layout
- `contracts/` — API schemas between control plane and orchestrator
- `docs/` — architecture, migration, and implementation notes
- `stacks/` — stack/plugin definitions
- `internal_notes/` — local notes and TODOs

## First milestone
Support OpenClaw as stack plugin #1 while keeping the current product behavior.
Once that works, add stack plugin #2 (for example PicoClaw or another simple Docker app) to prove the system is generic.

## Proposed MVP features
- create deployment
- update deployment config
- start / stop / restart deployment
- stream logs
- exec terminal session
- reconcile health
- create worker node when no suitable worker exists
- support shared workers and dedicated workers

## Non-goals for v1
- Kubernetes
- cross-region database replication
- fancy autoscaling heuristics
- multi-tenant plugin marketplace

## Why this exists
This is how 1mins stops being "OpenClaw hosting with extra code" and becomes a reusable deployment platform you can point at any Docker opportunity.
