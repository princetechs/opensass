# OpenSass Scaling Plan — Shared Worker Pool Architecture

## Overview

A cloud-agnostic container orchestration system. Multiple user containers packed onto shared worker servers, managed by the Rails management server.

```
┌─────────────────────────────────────────────────┐
│              MANAGEMENT SERVER                    │
│         (Rails + Nginx + DB + Redis)              │
│                                                   │
│  ┌──────────┐ ┌──────────┐ ┌──────────────────┐ │
│  │ Rails App│ │ Scheduler│ │ Health Monitor   │ │
│  │ (Puma)   │ │ (Job)    │ │ (Periodic Job)   │ │
│  └──────────┘ └──────────┘ └──────────────────┘ │
│                     │                             │
│              ┌──────┴──────┐                      │
│              │   Nginx     │ ← routes subdomains  │
│              │  (Reverse   │   to worker_ip:port  │
│              │   Proxy)    │                       │
│              └─────────────┘                      │
└─────────────────────────────────────────────────┘
         │ SSH + Docker commands
         ▼
┌──────────────┐  ┌──────────────┐  ┌──────────────┐
│  WORKER-1    │  │  WORKER-2    │  │  WORKER-3    │
│  (4GB RAM)   │  │  (8GB RAM)   │  │  (4GB Hetzner│
│              │  │              │  │              │
│ ┌──────────┐ │  │ ┌──────────┐ │  │ ┌──────────┐ │
│ │ User-A   │ │  │ │ User-D   │ │  │ │ User-G   │ │
│ │ 2GB      │ │  │ │ 2GB      │ │  │ │ 2GB      │ │
│ ├──────────┤ │  │ ├──────────┤ │  │ ├──────────┤ │
│ │ User-B   │ │  │ │ User-E   │ │  │ │ User-H   │ │
│ │ 2GB      │ │  │ │ 2GB      │ │  │ │ 2GB      │ │
│ └──────────┘ │  │ ├──────────┤ │  │ └──────────┘ │
│              │  │ │ User-F   │ │  │              │
│              │  │ │ 2GB      │ │  │              │
│              │  │ ├──────────┤ │  │              │
│              │  │ │ (free)   │ │  │              │
│              │  │ │ 2GB      │ │  │              │
│              │  │ └──────────┘ │  │              │
└──────────────┘  └──────────────┘  └──────────────┘
  AWS c7i-flex      AWS m7i-flex      Hetzner CX22
  2 slots            4 slots           2 slots
```

## Data Model

### WorkerNode (new model, replaces Worker)

| Field | Type | Description |
|-------|------|-------------|
| id | integer | PK |
| cloud_provider_id | integer | FK → CloudProvider |
| instance_id | string | AWS instance ID / Hetzner server ID |
| public_ip | string | Worker's public IP |
| private_ip | string | Worker's private IP (VPC) |
| status | string | provisioning / ready / full / draining / terminated |
| instance_type | string | t3.small, c7i-flex.large, CX22, etc. |
| region | string | ap-south-1, fsn1, etc. |
| total_memory_mb | integer | Total RAM in MB |
| allocated_memory_mb | integer | RAM allocated to containers |
| total_cpus | float | Total CPU cores |
| allocated_cpus | float | CPUs allocated to containers |
| max_containers | integer | Hard limit on containers |
| container_count | integer | Current container count |
| ssh_private_key | text | Encrypted, for SSH access |
| ssh_user | string | ec2-user / root |
| last_health_check | datetime | Last successful health check |
| error_message | text | Last error |
| launched_at | datetime | When instance was created |
| created_at/updated_at | datetime | Rails timestamps |

### Container (updated)

| Field | Type | Description |
|-------|------|-------------|
| ... existing fields ... | | |
| worker_node_id | integer | FK → WorkerNode (nullable for legacy local) |
| memory_mb | integer | Allocated memory (2048 or 4096) |
| cpus | float | Allocated CPUs (0.5, 1.0, 2.0) |
| port | integer | Port on the worker (18789, 18790, etc.) |

## Instance Types & Capacity

### AWS (Phase 1 — free tier)

| Type | vCPU | RAM | Slots (Std) | Slots (Pro) | Cost |
|------|------|-----|-------------|-------------|------|
| c7i-flex.large | 2 | 4GB | 2 | 1 | Free tier |
| m7i-flex.large | 2 | 8GB | 3* | 2 | Free tier |

*Reserve 500MB-1GB for OS overhead

### Hetzner (Phase 2 — when free tier ends)

| Type | vCPU | RAM | Slots (Std) | Slots (Pro) | Cost/mo |
|------|------|-----|-------------|-------------|---------|
| CX22 | 2 | 4GB | 2 | 1 | €3.99 |
| CX32 | 3 | 8GB | 3 | 2 | €7.49 |
| CX42 | 4 | 16GB | 7 | 3 | €14.99 |
| CX52 | 8 | 32GB | 15 | 7 | €29.99 |

### Resource Allocation Per Plan

| Plan | Memory | CPUs | Heap (Node.js) |
|------|--------|------|-----------------|
| Standard ($49/mo) | 2048 MB | 1.0 | 1536 MB |
| Pro ($65/mo) | 4096 MB | 2.0 | 3072 MB |

## Placement Scheduler

### Algorithm: Best Fit Decreasing

```ruby
class Workers::PlacementScheduler
  def find_or_create_slot(plan)
    required_memory = plan == "pro" ? 4096 : 2048
    required_cpus = plan == "pro" ? 2.0 : 1.0
    
    # 1. Find existing worker with capacity (best fit)
    worker = WorkerNode.ready
      .where("total_memory_mb - allocated_memory_mb >= ?", required_memory)
      .where("total_cpus - allocated_cpus >= ?", required_cpus)
      .order(Arel.sql("total_memory_mb - allocated_memory_mb ASC"))  # best fit
      .lock("FOR UPDATE SKIP LOCKED")
      .first
    
    return worker if worker
    
    # 2. No room — launch a new worker
    launch_new_worker(required_memory)
  end
  
  def launch_new_worker(min_memory)
    # Pick cheapest instance that fits
    # AWS free tier first, then Hetzner
    provider = select_provider(min_memory)
    instance_type = select_instance_type(provider, min_memory)
    
    Workers::NodeProvisioner.call(
      cloud_provider: provider,
      instance_type: instance_type
    )
  end
  
  def select_provider(min_memory)
    # Priority: AWS free tier → Hetzner (cheapest)
    aws = CloudProvider.active.where(provider_type: "aws").first
    hetzner = CloudProvider.active.where(provider_type: "hetzner").first
    
    # Use AWS while free tier lasts
    aws || hetzner || raise("No cloud provider configured")
  end
end
```

### Port Allocation on Workers

Each worker runs containers on sequential ports:
- First container: port 18789
- Second: port 18790
- Third: port 18791
- etc.

```ruby
def allocate_port(worker_node)
  used_ports = Container.where(worker_node: worker_node).pluck(:port)
  base_port = 18789
  (base_port..base_port + worker_node.max_containers).find { |p| !used_ports.include?(p) }
end
```

## Provisioning Flow

```
User creates project → Pays via Dodo → Webhook fires
                                          │
                                          ▼
                                ContainerProvisionJob
                                          │
                                          ▼
                              PlacementScheduler.find_or_create_slot
                                    │                    │
                            ┌───────┘                    └────────┐
                            ▼                                      ▼
                    Worker exists                          No capacity
                    with capacity                                  │
                            │                                      ▼
                            │                          NodeProvisioner
                            │                          (launch EC2/Hetzner)
                            │                                      │
                            │                              Wait for ready
                            │                              (TCP check)
                            │                                      │
                            │                              Install Docker
                            │                              Pull OC image
                            │                                      │
                            ▼◄─────────────────────────────────────┘
                    SSH into worker
                    docker run (with memory/cpu limits)
                    Copy config, fix permissions
                            │
                            ▼
                    Update Container record
                    Update WorkerNode allocated resources
                    Update Nginx routing
                            │
                            ▼
                    Project = RUNNING ✅
```

## Nginx Routing

```nginx
# /etc/nginx/tenant-ports.conf
# Format: "subdomain.1mins.in" worker_ip:port;

"devsan-44.1mins.in"  13.200.40.172:18789;
"mybot-45.1mins.in"   13.200.40.172:18790;   # same worker, different port
"pro-46.1mins.in"     3.108.10.218:18789;    # different worker
```

Manager Nginx proxies all requests to the correct worker:port.

## Health Monitoring

### WorkerNode Health (every 5 min)
```ruby
class Workers::HealthCheckJob < ApplicationJob
  def perform
    WorkerNode.where(status: [:ready, :full]).find_each do |node|
      # 1. Check SSH reachable
      # 2. Check Docker running
      # 3. Verify container count matches DB
      # 4. Update allocated resources from actual Docker stats
      # 5. Mark unreachable workers as error after 3 consecutive fails
    end
  end
end
```

### Container Health (every 5 min)
```ruby
# SSH to worker → docker inspect container → check health
# If container down → restart it
# If worker down → mark containers as error
```

## Auto-Scaling Rules

### Scale Up
- When ALL workers are ≥80% memory allocated
- Or when a new container request can't be placed
- Launch cheapest instance that fits

### Scale Down  
- When a worker has 0 containers for >30 minutes
- Drain it (stop accepting new containers) → terminate after empty
- Never terminate the last worker

## Implementation Phases

### Phase 1: AWS Free Tier (NOW)
- [ ] Create `WorkerNode` model + migration
- [ ] Build `PlacementScheduler`
- [ ] Build `NodeProvisioner` (launch EC2, install Docker)
- [ ] Update `ContainerProvisionJob` to use scheduler
- [ ] Update provisioner to SSH + docker run on remote worker
- [ ] Update nginx routing for remote workers
- [ ] Port allocation per worker
- [ ] Health checks
- **Goal: 2-4 workers on free tier, 4-8 Standard users**

### Phase 2: Hetzner (when free tier ends)
- [ ] Add Hetzner to provider selection
- [ ] Hetzner snapshot with Docker pre-installed (faster boot)
- [ ] Update scheduler to prefer Hetzner (cheaper)
- [ ] Mixed fleet: some AWS, some Hetzner
- **Goal: CX32 (€7.49/mo) hosts 3 users → cost $2.50/user**

### Phase 3: Optimization
- [ ] Pre-baked AMI/snapshot (Docker + OpenClaw pre-installed)
- [ ] Warm pool (1 spare worker always ready)
- [ ] Container migration (move containers between workers)
- [ ] Usage-based billing (scale container resources up/down)
- [ ] Multiple regions

## Cost Analysis

### Phase 1: AWS Free Tier
| Users | Workers | Instance | Monthly Cost |
|-------|---------|----------|-------------|
| 1-2 | 1 | c7i-flex.large | $0 |
| 3-4 | 2 | c7i-flex.large | $0 |
| 5-8 | 2 | m7i-flex.large | $0 |
| 9+ | Need Phase 2 | — | — |

**Revenue at 4 users: 4 × $49 = $196/mo, Cost: $0**

### Phase 2: Hetzner Scale
| Users | Workers | Instance | Monthly Cost | Cost/User |
|-------|---------|----------|-------------|-----------|
| 10 | 2 | CX42 (16GB) | €30 | €3.00 |
| 20 | 3 | CX42 (16GB) | €45 | €2.25 |
| 50 | 4 | CX52 (32GB) | €120 | €2.40 |
| 100 | 7 | CX52 (32GB) | €210 | €2.10 |

**Revenue at 50 users: 50 × $49 = $2,450/mo, Cost: ~$130 → 95% margin**

## File Structure

```
app/
  models/
    worker_node.rb          # New: shared worker server
    container.rb            # Updated: add worker_node_id, memory_mb, cpus, port
  services/
    workers/
      placement_scheduler.rb  # New: find best worker for a container
      node_provisioner.rb     # New: launch & setup a worker EC2/Hetzner
      node_destroyer.rb       # New: terminate a worker
      node_health_checker.rb  # New: check worker health
    containers/
      provisioner.rb         # Updated: use scheduler, deploy to remote worker
      destroyer.rb           # Updated: SSH to worker to remove container
      stopper.rb             # Updated: SSH to worker to stop container
      launcher.rb            # Updated: SSH to worker to start container
    cloud/
      aws_provider.rb        # Exists: launch/terminate EC2
      hetzner_provider.rb    # Exists: launch/terminate Hetzner
      base_provider.rb       # Exists: SSH + Docker commands
  jobs/
    container_provision_job.rb    # Updated: use scheduler
    worker_health_check_job.rb    # New: periodic health checks
    worker_scale_job.rb           # New: auto-scale up/down
```
