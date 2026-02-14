# 1mins.in — Implementation Plan

## Core Infrastructure ✅

- [x] Rails 8 app with PostgreSQL 16, Redis 6, SolidQueue
- [x] Devise authentication + Google OAuth (OmniAuth)
- [x] Tenant/Project/User models with AASM state machines
- [x] Docker container provisioning (local + remote)
- [x] Nginx reverse proxy with wildcard SSL (`*.1mins.in`)
- [x] Let's Encrypt wildcard certificate

## Multi-Tenancy ✅

- [x] Tenant model with subdomain
- [x] Project model (1 project = 1 OpenClaw instance)
- [x] Auto-create Tenant on Google OAuth first login
- [x] Per-project gateway token generation
- [x] Subdomain routing: `{name}-{id}.1mins.in`

## Payments ✅

- [x] Dodo Payments integration (`Dodo::Client`)
- [x] `ServerPlan` with Dodo product ID mapping
- [x] Price sync from Dodo API (1-hour cache)
- [x] Webhook-driven provisioning (payment → `mark_paid!` → provision)
- [x] Standard ($49/mo) and Pro ($65/mo) plans

## Container Management ✅

- [x] `Containers::ConfigBuilder` — generates `openclaw.json` + `auth-profiles.json`
- [x] `Containers::Launcher` — start/restart (local + SSH)
- [x] `Containers::Stopper` — stop (local + SSH)
- [x] `Containers::Destroyer` — remove + deallocate resources + trigger drain
- [x] `Containers::HealthChecker` — Docker inspect + HTTP probe
- [x] `Containers::NginxUpdater` — regenerate nginx tenant-ports.conf
- [x] `Containers::ApiKeyResolver` — resolve API keys from user/project
- [x] `Containers::TerminalService` — web terminal via Docker exec
- [x] Claude Max token detection (`sk-ant-oat01-*` → auth-profiles.json)
- [x] Memory limits per plan (Standard 1536MB, Pro 3584MB)
- [x] Swap limits (2x memory)
- [x] Node.js heap limits via `--max-old-space-size`
- [x] Container naming: `openclaw-{subdomain}-{id}` (local), `openclaw-{id}` (remote)

## Worker Pool ✅

- [x] `WorkerNode` model with AASM (provisioning/ready/full/draining/terminated/error)
- [x] `Workers::PlacementScheduler` — best-fit bin-packing, `FOR UPDATE SKIP LOCKED`
- [x] `Workers::NodeProvisioner` — launch EC2/Hetzner, install Docker, pull image
- [x] `ContainerProvisionJob` — full pipeline: scheduler → deploy → config → nginx
- [x] `WorkerDrainJob` — auto-terminate empty workers (5-min delay)
- [x] Port allocation scoped to worker_node_id
- [x] Local worker detection (`127.0.0.1`)
- [x] SSH-based remote management (`Net::SSH`)

## Cloud Providers ✅

- [x] `Cloud::BaseProvider` with SSH utilities
- [x] `Cloud::AwsProvider` — EC2 create/destroy/status
- [x] `Cloud::HetznerProvider` — Hetzner create/destroy/status
- [x] `Cloud::ProviderFactory` — provider selection
- [x] `CloudProvider` model with encrypted credentials
- [x] Capacity map per instance type

## Health & Monitoring ✅

- [x] `ContainerHealthJob` — per-container, self-rescheduling (5 min)
- [x] `HealthCheckSchedulerJob` — schedule checks for all running containers
- [x] `ContainerCleanupJob` — clean old stopped/error containers
- [x] Auto-stop detection (Docker inspect → update status)

## Background Jobs ✅

- [x] `ContainerProvisionJob`
- [x] `ContainerHealthJob`
- [x] `ContainerRestartJob`
- [x] `ContainerCleanupJob`
- [x] `WorkerDrainJob`
- [x] `HealthCheckSchedulerJob`
- [x] `ApiTokenCleanupJob`

---

## TODO / Planned

### Infrastructure
- [ ] Elastic IP for management server
- [ ] Pre-baked AMI with Docker + OpenClaw image
- [ ] Warm worker pool (1 spare always ready)
- [ ] Container migration between workers

### Features
- [ ] Usage analytics dashboard
- [ ] Worker utilization monitoring UI
- [ ] Container logs viewer in web UI
- [ ] Plan upgrade/downgrade flow
- [ ] Multiple projects per tenant
- [ ] Custom domain support (CNAME)
- [ ] Telegram bot integration UI improvements

### Reliability
- [ ] Worker health check job (SSH reachability)
- [ ] Auto-restart failed containers
- [ ] Alerting on worker errors
- [ ] Database backups automation

### Scale
- [ ] Multi-region deployment
- [ ] Hetzner as primary provider (post-free-tier)
- [ ] Larger instance types for high-density packing
- [ ] Dedicated worker option for Pro
