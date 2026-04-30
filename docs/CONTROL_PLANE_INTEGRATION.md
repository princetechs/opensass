# Control Plane Integration Notes

## Rails-side client contract
The Rails app should talk only to the orchestrator, never directly to Docker or cloud APIs.

### Suggested client methods
- `create_deployment(project:)`
- `fetch_deployment(project:)`
- `start_deployment(project:)`
- `stop_deployment(project:)`
- `restart_deployment(project:)`
- `reconfigure_deployment(project:)`
- `destroy_deployment(project:)`
- `fetch_logs(project:, tail:)`
- `list_pairings(project:)`
- `approve_pairing(project:, sender_id:)`
- `revoke_pairing(project:, sender_id:)`

## Mapping from current opensass concepts
- `Project` remains customer-facing product record
- `agent_stack` evolves into `stack_type` or references a `StackType`
- `Container` runtime details move into orchestrator state / deployment metadata
- `WorkerNode` no longer belongs in portable Rails runtime path
- `CloudProvider` becomes control-plane catalog / preference, not execution logic

## Deployment state model
Recommended states:
- `pending_payment`
- `pending`
- `queued`
- `provisioning`
- `running`
- `stopped`
- `degraded`
- `failed`
- `destroying`
- `destroyed`

## Feature flags for migration
- `orchestrator.read_logs`
- `orchestrator.lifecycle_actions`
- `orchestrator.pairings`
- `orchestrator.provisioning`
- `orchestrator.terminal`

Turn them on one at a time.
