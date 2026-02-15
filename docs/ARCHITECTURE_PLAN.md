# 1mins.in — Architecture

## System Architecture

```
┌──────────────────────────────────────────────────┐
│            MANAGEMENT SERVER (1mins.in)            │
│                                                    │
│  Rails 8 + Puma    PostgreSQL 16    Redis 6        │
│  SolidQueue        Nginx (reverse proxy)           │
│                                                    │
│  ┌─────────────────────────────────────────────┐  │
│  │ Nginx: *.1mins.in → worker_ip:port          │  │
│  │ (tenant-ports.conf, auto-generated)          │  │
│  └─────────────────────────────────────────────┘  │
└──────────────────────────────────────────────────┘
         │ SSH + Docker commands (Net::SSH)
         ▼
┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│  WORKER-1    │  │  WORKER-2    │  │  WORKER-N    │
│  (4GB EC2)   │  │  (4GB EC2)   │  │  (Hetzner)   │
│              │  │              │  │              │
│ ┌──────────┐ │  │ ┌──────────┐ │  │ ┌──────────┐ │
│ │ User-A   │ │  │ │ User-C   │ │  │ │ User-E   │ │
│ │:18789    │ │  │ │:18789    │ │  │ │:18789    │ │
│ ├──────────┤ │  │ ├──────────┤ │  │ └──────────┘ │
│ │ User-B   │ │  │ │ User-D   │ │  │              │
│ │:18790    │ │  │ │:18790    │ │  │              │
│ └──────────┘ │  │ └──────────┘ │  │              │
└──────────────┘  └──────────────┘  └──────────────┘
```

---

## Provisioning Flow

```
User → Dodo Payment → Webhook → ContainerProvisionJob
                                        │
                                        ▼
                          PlacementScheduler.find_slot(plan)
                                │                │
                        Worker found         No capacity
                        with capacity              │
                                │                  ▼
                                │       NodeProvisioner.call
                                │       - Create WorkerNode record
                                │       - Launch EC2/Hetzner instance
                                │       - Wait for SSH ready (300s timeout)
                                │       - Install Docker, pull OpenClaw image
                                │       - Mark worker ready
                                │                  │
                                ▼◄─────────────────┘
                        deploy_local / deploy_remote
                        - docker run with memory/cpu limits
                        - docker cp config files
                        - chown + restart
                        - Create Container record
                        - Update WorkerNode allocation
                        - NginxUpdater.call
                                │
                                ▼
                        Project → running ✅
```

---

## Service Architecture

### Workers Namespace

```
Workers::PlacementScheduler
├── .find_slot(plan)           → Find or create worker with capacity
├── .allocate_port(worker)     → Next available port on worker
└── .launch_new_worker(mem)    → Trigger NodeProvisioner

Workers::NodeProvisioner
├── .call(cloud_provider:, instance_type:)
├── Creates WorkerNode record
├── Calls Cloud::ProviderFactory.for(provider)
├── Launches instance, waits for SSH
├── Installs Docker + pulls OpenClaw image
└── Marks worker ready

Workers::WarmPoolManager
├── .ensure_warm_instance         → Launch + stop 1 EC2 if none warm
├── .claim_warm_instance(plan)    → Start a warm_stopped instance for use
└── .warm_count                   → Number of warm_stopped workers
```

### Containers Namespace

```
Containers::ConfigBuilder
├── .call(project:, user:)
├── Builds openclaw.json (gateway config, env keys, Telegram)
├── Detects Claude Max tokens → auth-profiles.json
└── Returns { config_json:, auth_profiles_json: }

Containers::Launcher          → Start/restart (local shell or SSH)
Containers::Stopper           → Stop (local shell or SSH)
Containers::Destroyer         → Remove container, deallocate resources, trigger WorkerDrainJob
Containers::HealthChecker     → Docker inspect + HTTP health check
Containers::NginxUpdater      → Regenerate /etc/nginx/tenant-ports.conf
Containers::ApiKeyResolver    → Resolve API keys from user/project/tenant
Containers::TerminalService   → Docker exec sessions for web terminal
Containers::ConfigUpdater     → Live-update API keys + Telegram tokens without restart
```

### Cloud Namespace

```
Cloud::ProviderFactory.for(cloud_provider)  → Returns AwsProvider or HetznerProvider

Cloud::AwsProvider
├── create_server(name:, size:, region:, ssh_public_key:)
├── destroy_server(instance_id)
├── server_status(instance_id)
└── wait_for_ready(ip, timeout:)

Cloud::HetznerProvider          → Same interface, Hetzner API
```

---

## Local vs Remote Execution

Every container operation branches on `worker.local?`:

| Operation | Local | Remote |
|-----------|-------|--------|
| Start | `docker start {name}` | `Net::SSH` → `sudo docker start {name}` |
| Stop | `docker stop {name}` | `Net::SSH` → `sudo docker stop {name}` |
| Destroy | `docker rm -f {name}` | `Net::SSH` → `sudo docker rm -f {name}` |
| Health | `docker inspect` + `curl localhost:{port}` | SSH inspect + `curl {ip}:{port}` |
| Deploy | `docker run` + `docker cp` | SSH `docker run` + heredoc config |

SSH credentials stored encrypted on `WorkerNode` (`ssh_private_key`, `ssh_user`).

---

## Resource Allocation

### Per-Plan Limits

| | Standard | Pro |
|---|---------|-----|
| Container memory | 1536MB | 3584MB |
| Container swap | 3072MB | 7168MB |
| CPUs | 0.75 | 2.0 |
| Node.js heap | 1280MB | 3072MB |
| Scheduler allocation | 1792MB | 3840MB |

### Worker Capacity (CAPACITY_MAP)

| Instance Type | RAM | Max Containers |
|--------------|-----|---------------|
| t3.small | 2048MB | 1 |
| c7i-flex.large | 4096MB | 2 |
| m7i-flex.large | 7168MB | 3 |
| CX22 (Hetzner) | 3072MB | 2 |
| CX32 (Hetzner) | 7168MB | 3 |

---

## Auto-Scaling

### Scale Up
- Triggered by `PlacementScheduler` when no worker has capacity
- Launches cheapest instance that fits the plan's requirements
- Standard: c7i-flex.large (AWS) or CX22 (Hetzner)
- Pro needing >4GB: m7i-flex.large (AWS) or CX32 (Hetzner)

### Scale Down
- `Containers::Destroyer` deallocates resources on container removal
- If worker reaches 0 containers → schedules `WorkerDrainJob` (5-min delay)
- `WorkerDrainJob` terminates the cloud instance if still empty
- Local workers are never terminated

### Worker State Machine
```
provisioning → ready ⇄ full → draining → terminated
                 ↓                           ↑
               error                         │
                                             │
warm_stopped → starting → ready ─────────────┘
```
- `ready`: accepting new containers
- `full`: at capacity (auto-set when allocated_memory + 1536 > total_memory OR container_count >= max_containers)
- `draining`: marked for termination, no new containers
- `terminated`: cloud instance destroyed
- `warm_stopped`: pre-provisioned instance stopped (EBS-only cost ~$0.80/mo)
- `starting`: warm instance being started for assignment

---

## Health Monitoring

- `ContainerHealthJob`: per-container, every 5 minutes, self-rescheduling
- Checks: Docker inspect (`State.Running`) + HTTP probe to container port
- If container found stopped → updates Container + Project status
- `HealthCheckSchedulerJob`: schedules health checks for all running containers

---

## Config Generation

`Containers::ConfigBuilder` produces two files:

**openclaw.json:**
```json
{
  "gateway": {
    "mode": "gateway",
    "bind": "lan",
    "auth": { "token": "{gateway_token}" },
    "controlUi": { "allowInsecureAuth": true },
    "trustedProxies": ["172.17.0.0/16", "127.0.0.1"]
  },
  "env": { "ANTHROPIC_API_KEY": "..." },
  "agents": { "defaults": { "model": { "primary": "anthropic/claude-sonnet-4-20250514" } } }
}
```

**auth-profiles.json** (only for Claude Max `sk-ant-oat01-*` tokens):
```json
{
  "version": 1,
  "profiles": {
    "anthropic:claudemax": { "type": "token", "provider": "anthropic", "token": "sk-ant-oat01-..." }
  }
}
```
