# Implementation TODO

## MVP
- add request auth (bearer token or HMAC)
- persist deployments in a real store
- load stack definitions from `stacks/*/stack.yaml`
- add provider adapter interface
- add runtime adapter interface
- add worker inventory + placement policy
- add OpenClaw config renderer ported from opensass
- add logs and exec backed by worker runtime
- add webhook/event callback into control plane

## First extraction targets from opensass
- Docker client
- cloud provider adapters
- worker placement scheduler
- warm pool manager
- OpenClaw config rendering
- pairing manager
- terminal handling

## Proof that the architecture is real
After OpenClaw works, add a second simple stack plugin and deploy it without changing control-plane logic.
