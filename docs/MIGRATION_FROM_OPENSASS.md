# Migration from opensass

## Goal
Move `opensass` from mixed control-plane/execution-plane architecture into a clean split without breaking the current OpenClaw product.

## Current blockers inside opensass
- direct Docker client usage
- local worker `127.0.0.1` assumption
- SSH and cloud logic inside Rails runtime path
- OpenClaw-specific config rendering in core provisioning flow
- local Nginx mutation from app code
- terminal access tied to Rails process

## Safe migration phases

### Phase 0 — define contracts
- document deployment API
- document event model
- define stack definition shape
- define provider and runtime capabilities

### Phase 1 — compatibility adapter in Rails
- create `OrchestratorClient`
- keep old code path behind feature flag
- translate current `Project` actions into orchestrator requests

### Phase 2 — OpenClaw plugin extraction
- move OpenClaw config rendering into orchestrator stack plugin
- move Docker/SSH/cloud services into orchestrator codebase
- preserve existing project UI in Rails

### Phase 3 — action migration
Move these operations first because they are easier than full provisioning:
- logs
- restart
- stop
- start
- pairing reads/writes
- health inspection

### Phase 4 — provisioning migration
- create deployment via orchestrator
- select worker or create worker
- deploy OpenClaw stack
- callback/event status into Rails

### Phase 5 — portable web app move
Once Rails no longer directly needs Docker/SSH/local Nginx:
- deploy Rails to Heroku / Railway / Render
- keep orchestrator on stable infra
- keep workers on AWS / Hetzner / Oracle / others

### Phase 6 — generalize platform
- add second stack plugin
- add stack catalog
- add provider policy UI
- add dedicated/shared policy controls

## Hosting recommendation

### Control plane
Use whichever is cheapest/easiest now:
- Railway
- Render
- Heroku

### Orchestrator
Use one stable box with good outbound cloud API access and Docker/SSH tooling.
- AWS is fine initially
- Hetzner is fine if latency/location is acceptable

### Worker clouds
Let policy decide:
- Hetzner first for cost-sensitive workloads
- AWS when region/features matter
- Oracle when cheap/free burst capacity is worth the hassle

## Key rule
The control plane should never again care whether a deployment runs on AWS, Hetzner, Oracle, or a reused worker. That belongs entirely to orchestrator policy.
