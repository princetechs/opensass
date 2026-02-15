# 1mins.in — Scaling Plan

## Phase 1: Shared Worker Pool ✅ COMPLETE

### What's Implemented

- **WorkerNode model** with AASM state machine (provisioning → ready → full → draining → terminated)
- **PlacementScheduler** — best-fit bin-packing with `FOR UPDATE SKIP LOCKED` for concurrency safety
- **NodeProvisioner** — launches EC2/Hetzner instances, installs Docker, pulls OpenClaw image
- **ContainerProvisionJob** — full provisioning pipeline: scheduler → deploy → config inject → nginx update
- **WorkerDrainJob** — auto-terminates empty remote workers after 5-minute delay
- **Port allocation** — scoped to worker_node_id (composite unique index), local starts at 18790, remote at 18789
- **Memory limits per plan** — Standard: 1536MB container / 1792MB allocation, Pro: 3584MB / 3840MB
- **Remote container management** — all operations (start/stop/destroy/health) work over SSH
- **Nginx routing** — auto-generated `tenant-ports.conf` maps subdomains to worker_ip:port
- **Health monitoring** — per-container health checks every 5 minutes

### Capacity Math

```
4GB Worker (c7i-flex.large):
  Total: 4096MB
  OS overhead: ~512MB
  Available: ~3584MB
  Standard containers: 2 × 1792MB = 3584MB ✅
  Pro containers: 1 × 3840MB → needs full server

8GB Worker (m7i-flex.large):
  Total: 7168MB (usable)
  Standard containers: 3 × 1792MB = 5376MB ✅
  Pro containers: 1 × 3840MB + headroom ✅
```

### Current Instance Types

| Type | Provider | RAM | Max Containers | Cost |
|------|----------|-----|---------------|------|
| c7i-flex.large | AWS | 4GB | 2 | Free tier |
| m7i-flex.large | AWS | 8GB | 3 | Free tier |
| CX22 | Hetzner | 4GB | 2 | €3.99/mo |
| CX32 | Hetzner | 8GB | 3 | €7.49/mo |

---

## Phase 2: Warm Pool ✅ COMPLETE (Task 034)

### What's Implemented

- **WarmPoolManager** maintains 1 stopped EC2 instance (~$0.80/mo storage cost)
- **IntentDetectionJob** fires when user visits New Project page (pre-warms before payment)
- **IdleReaperJob** cleans up idle warm instances after 5 minutes of no assignment
- **WorkerNode** has new states: `warm_stopped` and `starting`
- **PlacementScheduler** tries warm pool first → start stopped instance (~60s) before cold provision (~3-5min)
- Cloud-agnostic: works with both AWS and Hetzner providers

### Warm Pool Flow

```
User visits New Project → IntentDetectionJob → WarmPoolManager.ensure_warm_instance
                                                        │
                                              Already warm? → Skip
                                              No warm?     → Launch + stop EC2
                                                        │
User pays → PlacementScheduler.find_slot
                    │
            Warm instance? → Start it (~60s) ✅
            No warm?       → Cold provision (~3-5min)
```

### Cost
| State | Monthly Cost |
|-------|-------------|
| Warm stopped EC2 (EBS only) | ~$0.80 |
| Running (when assigned) | Normal instance rate |

---

## Phase 3: Further Optimization (Planned)

- [ ] Pre-baked AMI/snapshot with Docker + OpenClaw image pre-installed (faster provisioning)
- [ ] Elastic IPs for management server
- [ ] Container migration between workers (rebalancing)
- [ ] Hetzner as primary provider when AWS free tier ends

---

## Phase 4: Scale (Planned)

- [ ] Multiple regions (currently: ap-south-1 AWS, fsn1 Hetzner)
- [ ] Usage-based billing (scale container resources dynamically)
- [ ] Larger instance types (CX42 16GB, CX52 32GB)
- [ ] Dedicated worker option for Pro users
- [ ] Monitoring dashboard for worker utilization

---

## Cost Projections

### AWS Free Tier (Phase 1)
| Users | Workers | Monthly Cost | Revenue |
|-------|---------|-------------|---------|
| 1-2 | 1 | $0 | $49-98 |
| 3-4 | 2 | $0 | $147-196 |

### Hetzner (Phase 2)
| Users | Workers | Instance | Cost | Revenue | Margin |
|-------|---------|----------|------|---------|--------|
| 10 | 5 | CX22 | ~€20 | $490 | 96% |
| 50 | 25 | CX22 | ~€100 | $2,450 | 96% |
| 100 | 15 | CX32 | ~€112 | $4,900 | 97% |
