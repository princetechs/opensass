# Task 033: Warm Pool with Intent-Based Spin-Up

## Objective
Reduce container deployment wait time by maintaining a pre-warmed stopped EC2 instance and starting it based on user intent signals. Cuts provisioning from ~3 min to ~45-60s at near-zero idle cost (~$0.80/mo).

## Architecture

### Components
1. **WarmPoolManager** — Ensures 1 stopped EC2 instance is always available
2. **IntentDetector** — Starts stopped instance when user shows purchase intent
3. **IdleReaper** — Stops instances that were started but unused after 5 min
4. **WorkerDrainJob update** — Stop instead of terminate (keep 1 stopped spare)

### Flow
```
User visits "New Project" page
  → IntentDetector checks capacity
  → No room? Start the stopped warm instance
  → User fills form, selects plan, pays (~2-3 min)
  → Server ready by deploy time

5 min pass with no deploy on intent-started instance?
  → IdleReaper stops it again

Instance gets containers deployed?
  → WarmPoolManager provisions a new stopped replacement
```

### WorkerNode States
- `active` — running, has containers
- `idle` — running, no containers (drain candidate)  
- `warm_stopped` — stopped EC2, ready to start (the warm pool)
- `provisioning` — being created
- `starting` — stopped → starting transition

## Prerequisites
- Cloud::AwsProvider must support `start_instance` and `stop_instance`
- WorkerNode model needs `warm_stopped` and `starting` states
- AMI pre-baked with Docker + OpenClaw (existing AMI works)

## Steps

### Step 1: Add WorkerNode states
- Add `warm_stopped` and `starting` to status enum
- Migration if status is enum column, or just string values

### Step 2: AWS Provider — start/stop instance
- `Cloud::AwsProvider#stop_instance(instance_id)` — ec2.stop_instances
- `Cloud::AwsProvider#start_instance(instance_id)` — ec2.start_instances  
- `Cloud::AwsProvider#wait_until_running(instance_id)` — poll until running, return new public IP

### Step 3: WarmPoolManager service
```ruby
# app/services/warm_pool_manager.rb
class WarmPoolManager
  MINIMUM_WARM = 1

  def ensure_warm_pool!
    warm_count = WorkerNode.where(status: "warm_stopped").count
    if warm_count < MINIMUM_WARM
      provision_warm_instance!
    end
  end

  def claim_warm_instance!(plan)
    # Find a stopped instance, start it, return WorkerNode
    node = WorkerNode.where(status: "warm_stopped").first
    return nil unless node
    
    node.update!(status: "starting")
    provider = Cloud::AwsProvider.new(node.cloud_provider)
    provider.start_instance(node.instance_id)
    new_ip = provider.wait_until_running(node.instance_id)
    node.update!(status: "active", ip_address: new_ip)
    
    # Provision replacement warm instance in background
    WarmPoolReplenishJob.perform_later
    
    node
  end

  private

  def provision_warm_instance!
    # Use existing NodeProvisioner but stop after Docker install
    # Or: launch from AMI, then immediately stop
    provider_record = CloudProvider.first
    provider = Cloud::AwsProvider.new(provider_record)
    
    instance_id, ip = provider.launch_instance(
      name: "1mins-warm-#{SecureRandom.hex(4)}",
      instance_type: "c7i-flex.large"
    )
    
    # Wait for it to be running, install Docker, then stop
    provider.wait_until_running(instance_id)
    # Run Docker install via SSH
    install_docker(ip)
    # Stop it
    provider.stop_instance(instance_id)
    
    WorkerNode.create!(
      cloud_provider: provider_record,
      instance_id: instance_id,
      ip_address: ip,
      status: "warm_stopped",
      capacity_mb: 3840 # 4GB - OS headroom
    )
  end
end
```

### Step 4: IntentDetector — hook into ProjectsController
```ruby
# In ProjectsController#new (user visits create project page)
def new
  @project = Project.new
  IntentDetectionJob.perform_later(current_user.id)
end
```

```ruby
# app/jobs/intent_detection_job.rb
class IntentDetectionJob < ApplicationJob
  queue_as :default

  def perform(user_id)
    # Check if there's room for at least a Standard plan (1536 MB)
    has_capacity = WorkerNode.where(status: "active").any? do |node|
      node.available_capacity_mb >= 1536
    end
    
    return if has_capacity

    # Check if a warm instance is already starting (another user triggered it)
    return if WorkerNode.where(status: "starting").exists?

    # Start a warm instance
    manager = WarmPoolManager.new
    node = manager.claim_warm_instance!(:standard)
    
    if node
      # Schedule reaper — if no container deployed in 5 min, stop it
      IdleReaperJob.set(wait: 5.minutes).perform_later(node.id)
    else
      # No warm instance available, cold provision one for next time
      WarmPoolReplenishJob.perform_later
    end
  end
end
```

### Step 5: IdleReaperJob — stop/terminate unused intent-started instances
```ruby
# app/jobs/idle_reaper_job.rb
class IdleReaperJob < ApplicationJob
  queue_as :default

  def perform(worker_node_id)
    node = WorkerNode.find_by(id: worker_node_id)
    return unless node
    return unless node.status == "active"
    return if node.containers.where(status: "running").any?
    
    # No containers after 5 min — this was a tire-kicker
    provider = Cloud::AwsProvider.new(node.cloud_provider)
    
    warm_count = WorkerNode.where(status: "warm_stopped").count
    
    if warm_count < WarmPoolManager::MINIMUM_WARM
      # Keep this one as the warm spare — just stop it
      provider.stop_instance(node.instance_id)
      node.update!(status: "warm_stopped")
      Rails.logger.info("[IdleReaper] Stopped node #{node.id} — returned to warm pool")
    else
      # Already have enough warm spares — terminate to save even EBS cost
      provider.terminate_instance(node.instance_id)
      node.update!(status: "terminated")
      Rails.logger.info("[IdleReaper] Terminated excess node #{node.id}")
    end
  end
end
```

**Multi-user edge cases:**
- Multiple users hit "New Project" at the same time → only the first triggers a warm start (others see `status: "starting"` and skip)
- Multiple tire-kickers, no one pays → IdleReaperJob fires per node, keeps exactly 1 stopped warm spare, terminates the rest
- A user pays while another's intent-started server is booting → that server gets used, replacement warm instance provisioned in background

Schedule from IntentDetectionJob:
```ruby
# After starting a warm instance:
IdleReaperJob.set(wait: 5.minutes).perform_later(node.id)
```

### Step 6: Update WorkerDrainJob
- When draining an empty worker: stop instead of terminate if warm pool < MINIMUM_WARM
- Only terminate if we already have enough warm instances

### Step 7: PlacementScheduler update
- When finding a node, also consider starting a warm_stopped node
- Priority: active with capacity > warm_stopped (start it) > cold provision

## Test Cases

```ruby
# spec/tasks/task_033_spec.rb

RSpec.describe "Task 033: Warm Pool with Intent Detection" do
  describe WarmPoolManager do
    it "provisions a warm instance when pool is empty" do
      expect(WorkerNode.where(status: "warm_stopped").count).to eq(0)
      manager = WarmPoolManager.new
      manager.ensure_warm_pool!
      expect(WorkerNode.where(status: "warm_stopped").count).to eq(1)
    end

    it "claims and starts a warm instance" do
      create(:worker_node, status: "warm_stopped", instance_id: "i-test123")
      manager = WarmPoolManager.new
      node = manager.claim_warm_instance!(:standard)
      expect(node.status).to eq("active")
    end

    it "returns nil when no warm instances available" do
      manager = WarmPoolManager.new
      expect(manager.claim_warm_instance!(:standard)).to be_nil
    end
  end

  describe IntentDetectionJob do
    it "starts a warm instance when no capacity available" do
      # All nodes full
      create(:worker_node, status: "active", capacity_mb: 0)
      create(:worker_node, status: "warm_stopped", instance_id: "i-warm1")
      
      expect { IntentDetectionJob.perform_now(user.id) }
        .to change { WorkerNode.where(status: "starting").count }.by(1)
    end

    it "does nothing when capacity exists" do
      create(:worker_node, status: "active", capacity_mb: 2048)
      
      expect { IntentDetectionJob.perform_now(user.id) }
        .not_to change { WorkerNode.where(status: "warm_stopped").count }
    end
  end

  describe IdleReaperJob do
    it "stops instance with no containers after timeout" do
      node = create(:worker_node, status: "active", instance_id: "i-test")
      IdleReaperJob.perform_now(node.id)
      expect(node.reload.status).to eq("warm_stopped")
    end

    it "keeps instance running if containers exist" do
      node = create(:worker_node, status: "active")
      create(:container, worker_node: node, status: "running")
      IdleReaperJob.perform_now(node.id)
      expect(node.reload.status).to eq("active")
    end
  end

  describe "WorkerDrainJob warm pool integration" do
    it "stops instead of terminates when warm pool is below minimum" do
      node = create(:worker_node, status: "active", instance_id: "i-drain")
      # No other warm instances
      WorkerDrainJob.perform_now(node.id)
      expect(node.reload.status).to eq("warm_stopped")
    end
  end
end
```

## Success Criteria
- [ ] 1 stopped EC2 instance maintained as warm pool at all times
- [ ] Visiting "New Project" triggers capacity check + warm start if needed
- [ ] Stopped → running transition takes < 90 seconds
- [ ] Unused intent-started instances auto-stop after 5 minutes
- [ ] WorkerDrainJob stops (not terminates) when warm pool needs replenishing
- [ ] PlacementScheduler prefers warm instances over cold provisioning
- [ ] Idle cost of warm pool is < $1/month (EBS only)
- [ ] All test cases pass
