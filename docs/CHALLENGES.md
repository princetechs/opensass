# 1mins.in — Challenges & Solutions

## Infrastructure

### Docker Swarm → Direct Containers
**Problem:** Initially attempted Docker Swarm for orchestration. Hit image digest mismatches between nodes, OOM issues under Swarm's overhead, and unnecessary complexity for our scale.
**Solution:** Abandoned Swarm entirely. Switched to direct `docker run` commands over SSH. Simpler, more reliable, full control over container lifecycle.

### Container OOM Crashes
**Problem:** OpenClaw containers would get killed by the OOM killer, especially on 2GB Standard plan servers.
**Solution:** Added 2GB swap on all workers. Set explicit memory limits per plan: Standard 1536MB container + swap, Pro 3584MB + swap. Node.js heap capped via `--max-old-space-size` (1280MB Standard, 3072MB Pro).

### Port Conflicts
**Problem:** Local containers conflicted with the host OpenClaw instance running on port 18789.
**Solution:** Local containers start at port 18790 (18789 reserved for host). Remote workers start at 18789 since there's no host OpenClaw. Port allocation is sequential per worker via `PlacementScheduler.allocate_port`.

### EC2 Public IP Changes on Reboot
**Problem:** EC2 instances lose their public IP on stop/start. No Elastic IP allocated yet.
**Solution:** Currently accepted as a limitation. Nginx routing is updated dynamically via `NginxUpdater`. Elastic IP planned for management server.

### Orphan EC2 Workers
**Problem:** Old Swarm autoscaler left orphaned EC2 instances running and billing.
**Solution:** Manual cleanup of orphan instances. Disabled the old autoscale service. Current system uses `WorkerDrainJob` to auto-terminate empty workers after 5 minutes.

---

## Auto-Scaling

### Bin-Packing on 4GB Servers
**Problem:** Fitting 2 Standard users on a 4GB (c7i-flex.large) server. Need OS overhead + Docker overhead + 2 containers.
**Solution:** Capacity math: 1792MB allocation per Standard container (1536MB limit + overhead), leaving ~512MB for OS. `PlacementScheduler` uses best-fit decreasing algorithm with `FOR UPDATE SKIP LOCKED` for concurrent safety.

### Port Uniqueness Across Workers
**Problem:** Port column had a global uniqueness constraint. Two containers on different workers couldn't both use port 18789.
**Solution:** Changed to composite unique index `(worker_node_id, host_port)`. Each worker has its own port namespace.

### Worker Auto-Termination
**Problem:** Empty workers sitting idle cost money.
**Solution:** `WorkerDrainJob` fires 5 minutes after the last container is removed from a worker (triggered by `Containers::Destroyer`). If the worker is still empty, it drains and terminates the cloud instance. Local workers are never terminated.

---

## Authentication

### Claude Max Tokens vs API Keys
**Problem:** Claude Max subscription tokens (`sk-ant-oat01-*`) are not standard API keys. They can't be passed as `ANTHROPIC_API_KEY` env var — they need a different auth mechanism.
**Solution:** `ConfigBuilder` detects `sk-ant-oat01-*` prefix and writes an `auth-profiles.json` file with `mode: "token"` instead of passing as env var. File is placed at `/home/node/.openclaw/agents/main/agent/auth-profiles.json` inside the container.

### Google OAuth Auto-Creation
**Problem:** Need frictionless onboarding — users shouldn't have to manually create tenants.
**Solution:** Google OAuth callback auto-creates User + Tenant on first login. Subdomain derived from email/name.

### Manual Signup Confirmation
**Problem:** Manual (email/password) signups need verification to prevent abuse.
**Solution:** Devise `:confirmable` enabled. Manual signups require email confirmation before access. Google OAuth bypasses this (already verified by Google).

---

## Containers

### Docker Volume Permissions
**Problem:** OpenClaw expects `/home/node/.openclaw` to be writable by the `node` user inside the container. Mounting individual files broke permissions.
**Solution:** Mount entire directory as a named volume: `-v {name}-data:/home/node/.openclaw`. After container creation, `docker cp` config files in, then `chown -R node:node` to fix ownership.

### Config Injection Flow
**Problem:** Config needs to be inside the container before OpenClaw starts, but the volume is empty on first run.
**Solution:** Multi-step process:
1. Write config JSON to `/tmp/openclaw-configs/` on host
2. Start container with `--allow-unconfigured` flag
3. `docker cp` config into container
4. `docker exec` to fix ownership (`chown node:node`)
5. `docker restart` to pick up config

### Remote Container Management
**Problem:** All container operations (start/stop/destroy/health-check/logs) need to work on remote workers, not just locally.
**Solution:** Every service object (`Launcher`, `Stopper`, `Destroyer`, `HealthChecker`) checks `worker.local?` and branches: local uses shell commands, remote uses `Net::SSH` to execute the same Docker commands on the worker.

### Nginx Trusted Proxies
**Problem:** OpenClaw rejected requests from nginx reverse proxy as untrusted.
**Solution:** Added `trustedProxies: ["172.17.0.0/16", "127.0.0.1"]` to the generated `openclaw.json` config. Docker bridge network is 172.17.0.0/16.

---

## Payments

### Dodo Payments Test vs Live Mode
**Problem:** Dodo Payments has separate test/live environments with different product IDs and API keys.
**Solution:** Product IDs configurable via env vars (`DODO_PRODUCT_STARTER`, `DODO_PRODUCT_PRO`). API keys switch via `DODO_API_KEY`. `ServerPlan` syncs prices from Dodo API with 1-hour cache.

### Webhook-Driven Provisioning
**Problem:** Need to provision containers only after successful payment.
**Solution:** Flow: User picks plan → redirected to Dodo checkout → Dodo webhook fires on payment success → webhook handler calls `project.mark_paid!` → triggers `ContainerProvisionJob` → container deployed.

### Subscription Management
**Problem:** Each project needs its own subscription tracking.
**Solution:** Subscription state tracked per Project. `ServerPlan` maps plan IDs to Dodo product IDs. Price sync ensures displayed prices match Dodo's configured prices.

---

## Branding

### Rebrand from dplyr/OpenSass → 1mins.in
**Problem:** Original names (dplyr, OpenSass, OpenClawSaaS) didn't match the domain or product identity.
**Solution:** Rebranded to **1mins.in** — "deploy in 1 minute." Domain: `1mins.in` with wildcard `*.1mins.in` for tenant subdomains.

---

## Warm Pool

### Cold Start Latency
**Problem:** Provisioning a new EC2 instance takes 3-5 minutes. Users wait too long after payment.
**Solution:** `WarmPoolManager` maintains 1 stopped EC2 instance (~$0.80/mo EBS cost). `IntentDetectionJob` fires when user visits New Project page, ensuring a warm instance exists before they even pay. `PlacementScheduler` tries warm pool first — starting a stopped instance takes ~60s vs 3-5min cold provision.

### Idle Warm Instances
**Problem:** Warm instances could sit unused indefinitely if users don't complete payment.
**Solution:** `IdleReaperJob` runs periodically and cleans up warm instances that have been idle for >5 minutes with no assignment.

---

## Live Configuration

### API Key Changes Mid-Flight
**Problem:** Users want to change API keys or Telegram tokens without destroying and re-provisioning containers.
**Solution:** `Containers::ConfigUpdater` service writes updated config into running container via `docker cp` + `docker exec`, then triggers OpenClaw config reload. Settings UI exposes this as in-place edit.

---

## Telegram Pairing

### OpenClaw Pairing Format
**Problem:** OpenClaw stores pairing requests in `requests/{id}` format. PairingManager needed to read this correctly.
**Solution:** Updated `PairingManager` to read OpenClaw's native format, iterating `requests/` directory entries.

### Shell Escaping in Remote Commands
**Problem:** SSH commands with special characters broke when piped through `tee` for logging.
**Solution:** Fixed shell escaping by properly quoting commands passed through piped `tee`.

---

## Infrastructure Lessons

### trustedProxies Exact IP Match
**Problem:** OpenClaw's `trustedProxies` requires exact IP match for non-CIDR entries, not subnet guessing.
**Solution:** Use exact Docker bridge IP or CIDR notation (`172.17.0.0/16`).

### Docker Entrypoint Wipes Configs
**Problem:** OpenClaw's Docker entrypoint overwrites config files on container start.
**Solution:** Inject configs via `docker cp` after start, then restart the container to pick them up with `--allow-unconfigured`.

### Session Lock Fix
**Problem:** OpenClaw containers occasionally hit session lock errors preventing agent startup.
**Solution:** Remove session files (`rm -rf sessions/`) and restart the container.

---

## Branding

### Design System
**Colors:**
- Background: `#0a0a0a` (near-black)
- Primary: `#ef4444` (red-500)
- Secondary: `#64748b` (slate-500)
- Text: white
- Accents: Red gradients for CTAs, slate for secondary elements
