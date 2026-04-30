# Architecture

## 1. System split

### Control Plane
Runs cheaply anywhere.

Responsibilities:
- auth
- billing
- blog
- project/deployment request UI
- stack catalog
- config validation
- status pages
- audit history

The control plane **must not** depend on:
- local Docker socket
- local Nginx mutation
- SSH from app host
- local worker registry

### Orchestrator
Runs on stable infra you control.

Responsibilities:
- receive deployment requests
- resolve stack definition
- decide placement
- create worker if needed
- render env/json/yaml/files
- pull images and start containers
- restart/stop/destroy deployments
- expose logs and exec sessions
- reconcile health and idle cleanup

### Worker Nodes
Ephemeral or semi-persistent execution hosts.

Responsibilities:
- run customer stack containers
- expose ports
- persist configured volumes
- report health

Workers can be:
- shared
- dedicated
- warm stopped
- cold created on demand

## 2. Main primitives

### StackDefinition
Describes how to run a product.

Fields:
- `slug`
- `name`
- `runtime_kind`
- `images`
- `config_schema`
- `secret_schema`
- `capabilities`
- `healthcheck`
- `files_to_render`
- `exposed_endpoints`
- `default_resources`
- `placement_policy`

### Deployment
One customer instance of a stack.

Fields:
- `deployment_id`
- `external_ref` (control-plane project/deployment id)
- `stack_slug`
- `status`
- `desired_state`
- `provider`
- `region`
- `size`
- `dedicated`
- `config_payload`
- `secret_refs`
- `worker_assignment`
- `runtime_metadata`
- `endpoint_metadata`

### ProviderAdapter
Cloud API abstraction.

Methods:
- `create_server`
- `start_server`
- `stop_server`
- `destroy_server`
- `fetch_server`
- `list_sizes`
- `list_regions`

### RuntimeAdapter
Execution abstraction.

Methods:
- `deploy_stack`
- `reconfigure_stack`
- `start_stack`
- `stop_stack`
- `destroy_stack`
- `fetch_logs`
- `open_exec_session`
- `inspect_stack`

### PlacementPolicy
Determines whether to use an existing worker or create a new one.

Inputs:
- stack requirements
- memory/cpu requirements
- shared vs dedicated
- provider preference
- cost ceiling
- warm pool availability

## 3. Event flow

1. Control plane calls `POST /v1/deployments`
2. Orchestrator validates stack + config
3. Orchestrator selects worker or provisions new worker
4. Orchestrator deploys runtime
5. Orchestrator emits deployment events
6. Control plane shows status and actions
7. Later actions (restart/logs/exec/reconfigure/destroy) route through orchestrator only

## 4. Cost model

### No customer period
- cheap control plane host
- one small orchestrator host
- zero customer workers unless warm pool is enabled

### Customer growth period
- start with shared workers
- move premium workloads to dedicated workers
- bias to cheapest acceptable provider first
- keep placement rules configurable, not hardcoded

## 5. Why stack plugins matter
OpenClaw-specific behavior should live in the OpenClaw stack plugin, not in the platform core.

That pattern makes it easy to add:
- PicoClaw
- n8n
- Flowise
- custom bot stacks
- internal tools with Postgres/Redis sidecars

## 6. Recommended implementation order
1. Build contracts
2. Build OpenClaw stack plugin
3. Add Rails `OrchestratorClient`
4. Feature-flag orchestration path
5. Migrate logs / restart / destroy actions
6. Migrate provisioning
7. Remove direct Docker assumptions from Rails
8. Add second stack plugin
