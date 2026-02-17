# Task 042: Provision Resilience

## Edge Cases Found
1. **SSH not ready after warm start** — WarmPoolManager starts EC2/Hetzner but SSH takes 10-30s to come up. SafeDeployer fails immediately with "Connection refused"
2. **Stale "ready" nodes** — EC2 instance stopped but WorkerNode DB says "ready". SSH times out, provision fails
3. **No retry in ContainerProvisionJob** — fails once and gives up. User sees "error" forever
4. **No SSH readiness check** in WarmPoolManager after starting instance

## Fixes
1. **WarmPoolManager#claim_warm_instance!** — add SSH readiness wait after starting (up to 60s)
2. **SafeDeployer#deploy_remote_container** — add SSH retry with backoff (3 attempts, 10s intervals)
3. **ContainerProvisionJob** — add retry logic (3 attempts with backoff), mark failed node and try next
4. **HealthChecker** — when SSH times out on "ready" node, mark node as error/terminated
5. **PlacementScheduler#find_slot** — validate node is actually reachable before returning

## Test Cases
- SSH retry succeeds on 2nd attempt after warm start
- Stale node detected and skipped, falls through to next option
- Job retries on transient SSH failure
- Health checker marks unreachable node
- Full provision succeeds after SSH wait
