# Modular Platform Split for 1mins

This document defines the target split required to move the Rails web app off the current EC2 host while preserving the current OpenClaw product and opening the platform to any Dockerizable app.

## Rule
`opensass` becomes the **control plane**.

It should own:
- auth
- billing
- blog
- stack catalog
- deployment forms
- deployment state UI
- admin

It should not own:
- Docker
- cloud provider execution
- worker placement
- local Nginx mutation
- terminal execution
- direct SSH runtime logic

## Execution plane
A separate repo/service now exists at:
- `~/workspace/stack-orchestrator`

That service is the target home for:
- Docker lifecycle
- worker inventory
- AWS / Hetzner / Oracle adapters
- stack rendering
- logs / terminal / pairings
- health reconciliation
- shared vs dedicated placement policy

## Immediate implication
The current OpenClaw flow should be treated as the first stack plugin to migrate.

## Why this matters
Until this split exists, moving Rails to Heroku/Railway/Render is fake portability because provisioning still depends on same-machine assumptions.

## First code boundary to add in opensass
Introduce a single app-facing abstraction:
- `OrchestratorClient`

Every runtime action should gradually move behind that client.

## Migration order
1. logs
2. lifecycle actions (start/stop/restart)
3. pairings
4. terminal
5. provisioning
6. reconfiguration
7. final removal of direct Docker/SSH code from Rails runtime path

## Companion docs
- `opensass/docs/tasks/Task_045_Modular_Orchestrator_Platform.md`
- `stack-orchestrator/docs/ARCHITECTURE.md`
- `stack-orchestrator/contracts/openapi.yaml`
