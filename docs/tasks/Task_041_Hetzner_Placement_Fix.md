# Task 041: Hetzner Placement Fix

## Objective
Fix PlacementScheduler and WarmPoolManager to prefer Hetzner over AWS, matching the cost-optimization strategy.

## Problems
1. `WarmPoolManager#claim_warm_instance!` grabs first warm node — no Hetzner preference
2. `WarmPoolManager#provision_warm_instance!` uses `.active.first` (AWS) — no ordering
3. `WarmPoolManager#provision_warm_instance!` hardcodes `c7i-flex.large` (AWS instance type)
4. `PlacementScheduler#find_slot` ready-node query has no provider preference

## Changes
1. **PlacementScheduler#find_slot** — prefer Hetzner-hosted ready nodes
2. **WarmPoolManager#claim_warm_instance!** — prefer Hetzner warm nodes
3. **WarmPoolManager#provision_warm_instance!** — use Hetzner-first provider ordering + correct instance type per provider
4. **Extract provider preference ordering** into shared scope or method

## Test Cases
- Warm claim prefers Hetzner node over AWS node when both available
- Warm provision creates Hetzner instance (not AWS)
- Warm provision uses correct instance type per provider (cpx21 vs c7i-flex.large)
- PlacementScheduler prefers ready Hetzner node over ready AWS node
- Falls back to AWS when no Hetzner available

## Success Criteria
- All new tests pass
- Existing test suite unbroken
- New deployments land on Hetzner by default
