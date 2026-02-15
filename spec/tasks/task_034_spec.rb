# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 034: Warm Pool & Intent-Based Pre-Provisioning" do
  let(:cloud_provider) { create(:cloud_provider, :aws) }

  # Shared mock for cloud operations
  let(:mock_cloud) do
    instance_double(
      Cloud::AwsProvider,
      stop_server: true,
      start_server: true,
      destroy_server: true,
      server_status: { status: "running", public_ip: "1.2.3.4" },
      create_server: { instance_id: "i-new123", public_ip: "5.6.7.8", private_ip: nil },
      wait_for_ready: true
    )
  end

  before do
    allow(Cloud::ProviderFactory).to receive(:for).and_return(mock_cloud)
  end

  # ─── WarmPoolManager ────────────────────────────────────────────

  describe WarmPoolManager do
    subject(:manager) { described_class.new }

    describe "#capacity_available?" do
      it "returns true when a ready node has room" do
        create(:worker_node, :ready, :with_capacity, cloud_provider: cloud_provider)
        expect(manager.capacity_available?).to be true
      end

      it "returns false when all nodes are full" do
        create(:worker_node, :full, cloud_provider: cloud_provider)
        expect(manager.capacity_available?).to be false
      end

      it "returns false when no nodes exist" do
        expect(manager.capacity_available?).to be false
      end

      it "ignores warm_stopped nodes for capacity" do
        create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)
        expect(manager.capacity_available?).to be false
      end
    end

    describe "#claim_warm_instance!" do
      it "starts a warm_stopped instance and returns it as ready" do
        node = create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

        result = manager.claim_warm_instance!

        expect(result).to eq(node)
        expect(node.reload.status).to eq("ready")
        expect(node.public_ip).to eq("1.2.3.4")
      end

      it "calls start_server on the cloud provider" do
        node = create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

        expect(mock_cloud).to receive(:start_server).with(node.instance_id)
        manager.claim_warm_instance!
      end

      it "returns nil when no warm instances exist" do
        expect(manager.claim_warm_instance!).to be_nil
      end

      it "does NOT enqueue WarmPoolReplenishJob after claiming (deferred to provision)" do
        create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

        expect { manager.claim_warm_instance! }
          .not_to have_enqueued_job(WarmPoolReplenishJob)
      end

      it "handles cloud errors gracefully and returns nil" do
        node = create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)
        allow(mock_cloud).to receive(:start_server).and_raise(RuntimeError, "AWS error")

        expect(manager.claim_warm_instance!).to be_nil
        expect(node.reload.status).to eq("error")
        expect(node.error_message).to include("AWS error")
      end

      it "only claims one instance even if multiple are warm" do
        create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)
        create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

        manager.claim_warm_instance!
        expect(WorkerNode.where(status: "warm_stopped").count).to eq(1)
        expect(WorkerNode.where(status: "ready").count).to eq(1)
      end
    end

    describe "#ensure_warm_pool!" do
      it "provisions a warm instance when pool is empty" do
        # Mock NodeProvisioner to avoid real SSH/EC2
        fake_worker = create(:worker_node, :ready, cloud_provider: cloud_provider)
        allow(Workers::NodeProvisioner).to receive(:call).and_return(fake_worker)

        manager.ensure_warm_pool!

        expect(Workers::NodeProvisioner).to have_received(:call)
        expect(mock_cloud).to have_received(:stop_server).with(fake_worker.instance_id)
        expect(fake_worker.reload.status).to eq("warm_stopped")
      end

      it "does nothing when warm pool is at minimum" do
        create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

        allow(Workers::NodeProvisioner).to receive(:call)
        manager.ensure_warm_pool!

        expect(Workers::NodeProvisioner).not_to have_received(:call)
      end

      it "counts starting nodes toward the pool" do
        create(:worker_node, :starting, cloud_provider: cloud_provider)

        allow(Workers::NodeProvisioner).to receive(:call)
        manager.ensure_warm_pool!

        expect(Workers::NodeProvisioner).not_to have_received(:call)
      end
    end
  end

  # ─── IntentDetectionJob ─────────────────────────────────────────

  describe IntentDetectionJob do
    let(:user) { create(:user) }

    context "when capacity is available" do
      it "does nothing" do
        create(:worker_node, :ready, :with_capacity, cloud_provider: cloud_provider)

        expect_any_instance_of(WarmPoolManager).not_to receive(:claim_warm_instance!)
        IntentDetectionJob.perform_now(user.id)
      end
    end

    context "when no capacity and warm instance available" do
      it "starts the warm instance" do
        create(:worker_node, :full, cloud_provider: cloud_provider)
        warm = create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

        IntentDetectionJob.perform_now(user.id)

        expect(warm.reload.status).to eq("ready")
      end

      it "schedules IdleReaperJob for 5 minutes later" do
        create(:worker_node, :full, cloud_provider: cloud_provider)
        warm = create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

        expect { IntentDetectionJob.perform_now(user.id) }
          .to have_enqueued_job(IdleReaperJob).at(a_value_within(10.seconds).of(5.minutes.from_now))
      end
    end

    context "when no capacity and no warm instance" do
      it "does NOT cold-provision speculatively" do
        create(:worker_node, :full, cloud_provider: cloud_provider)

        expect { IntentDetectionJob.perform_now(user.id) }
          .not_to have_enqueued_job(WarmPoolReplenishJob)
      end
    end

    context "when another intent is already starting a server" do
      it "skips duplicate warm start" do
        create(:worker_node, :full, cloud_provider: cloud_provider)
        create(:worker_node, :starting, cloud_provider: cloud_provider)
        create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

        expect_any_instance_of(WarmPoolManager).not_to receive(:claim_warm_instance!)
        IntentDetectionJob.perform_now(user.id)
      end
    end
  end

  # ─── IdleReaperJob ──────────────────────────────────────────────

  describe IdleReaperJob do
    context "when node has no containers and no warm spare exists" do
      it "stops the instance and adds to warm pool" do
        node = create(:worker_node, :ready, container_count: 0, cloud_provider: cloud_provider)

        IdleReaperJob.perform_now(node.id)

        expect(mock_cloud).to have_received(:stop_server).with(node.instance_id)
        expect(node.reload.status).to eq("warm_stopped")
      end
    end

    context "when node has no containers but warm pool is full" do
      it "terminates the instance" do
        create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)
        node = create(:worker_node, :ready, container_count: 0, cloud_provider: cloud_provider)

        IdleReaperJob.perform_now(node.id)

        expect(mock_cloud).to have_received(:destroy_server).with(node.instance_id)
        expect(node.reload.status).to eq("terminated")
      end
    end

    context "when node has containers running" do
      it "leaves the instance alone" do
        node = create(:worker_node, :ready, container_count: 1, cloud_provider: cloud_provider)

        IdleReaperJob.perform_now(node.id)

        expect(mock_cloud).not_to have_received(:stop_server)
        expect(mock_cloud).not_to have_received(:destroy_server)
        expect(node.reload.status).to eq("ready")
      end
    end

    context "when node is local" do
      it "skips local nodes" do
        node = create(:worker_node, :local, status: "ready", container_count: 0)

        IdleReaperJob.perform_now(node.id)

        expect(mock_cloud).not_to have_received(:stop_server)
      end
    end

    context "when node is already warm_stopped" do
      it "does nothing" do
        node = create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

        IdleReaperJob.perform_now(node.id)

        expect(mock_cloud).not_to have_received(:stop_server)
        expect(mock_cloud).not_to have_received(:destroy_server)
      end
    end

    context "when node doesn't exist" do
      it "handles gracefully" do
        expect { IdleReaperJob.perform_now(999999) }.not_to raise_error
      end
    end
  end

  # ─── WorkerDrainJob (warm pool integration) ─────────────────────

  describe WorkerDrainJob do
    context "when warm pool is below minimum" do
      it "stops the worker instead of terminating" do
        node = create(:worker_node, :ready, container_count: 0, cloud_provider: cloud_provider)

        WorkerDrainJob.perform_now(node.id)

        expect(mock_cloud).to have_received(:stop_server).with(node.instance_id)
        expect(mock_cloud).not_to have_received(:destroy_server)
        expect(node.reload.status).to eq("warm_stopped")
        expect(node.allocated_memory_mb).to eq(0)
        expect(node.allocated_cpus).to eq(0.0)
        expect(node.container_count).to eq(0)
      end
    end

    context "when warm pool is at minimum" do
      it "terminates the worker" do
        create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)
        node = create(:worker_node, :ready, container_count: 0, cloud_provider: cloud_provider)

        WorkerDrainJob.perform_now(node.id)

        expect(mock_cloud).to have_received(:destroy_server).with(node.instance_id)
        expect(node.reload.status).to eq("terminated")
      end
    end

    context "when node has containers" do
      it "does nothing" do
        node = create(:worker_node, :ready, container_count: 1, cloud_provider: cloud_provider)

        WorkerDrainJob.perform_now(node.id)

        expect(mock_cloud).not_to have_received(:stop_server)
        expect(mock_cloud).not_to have_received(:destroy_server)
      end
    end

    context "when node is local" do
      it "skips local nodes" do
        node = create(:worker_node, :local, status: "ready", container_count: 0)

        WorkerDrainJob.perform_now(node.id)

        expect(mock_cloud).not_to have_received(:stop_server)
        expect(mock_cloud).not_to have_received(:destroy_server)
      end
    end

    context "when node is already terminated" do
      it "does nothing" do
        node = create(:worker_node, status: "terminated", cloud_provider: cloud_provider)

        WorkerDrainJob.perform_now(node.id)

        expect(mock_cloud).not_to have_received(:stop_server)
        expect(mock_cloud).not_to have_received(:destroy_server)
      end
    end
  end

  # ─── PlacementScheduler (warm pool integration) ─────────────────

  describe Workers::PlacementScheduler do
    describe ".find_slot" do
      context "when active nodes have capacity" do
        it "returns the active node (no warm start needed)" do
          node = create(:worker_node, :ready, :with_capacity, cloud_provider: cloud_provider)

          result = Workers::PlacementScheduler.find_slot("standard")

          expect(result).to eq(node)
          expect(mock_cloud).not_to have_received(:start_server)
        end
      end

      context "when no active capacity but warm instance exists" do
        it "starts the warm instance and returns it" do
          create(:worker_node, :full, cloud_provider: cloud_provider)
          warm = create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)

          result = Workers::PlacementScheduler.find_slot("standard")

          expect(result).to eq(warm)
          expect(result.reload.status).to eq("ready")
          expect(mock_cloud).to have_received(:start_server).with(warm.instance_id)
        end
      end

      context "when no capacity and no warm instance" do
        it "falls back to cold provisioning" do
          create(:worker_node, :full, cloud_provider: cloud_provider)
          create(:cloud_provider) # ensure a platform-level provider exists
          # Mock NodeProvisioner for cold provision
          new_worker = build(:worker_node, :ready, cloud_provider: cloud_provider)
          allow(Workers::NodeProvisioner).to receive(:call).and_return(new_worker)

          result = Workers::PlacementScheduler.find_slot("standard")

          expect(result).to eq(new_worker)
        end
      end
    end
  end

  # ─── WorkerNode state machine ───────────────────────────────────

  describe WorkerNode, "warm pool states" do
    it "transitions from ready to warm_stopped via warm_stop" do
      node = create(:worker_node, :ready, cloud_provider: cloud_provider)
      node.warm_stop!
      expect(node.status).to eq("warm_stopped")
    end

    it "transitions from warm_stopped to starting via start_warm" do
      node = create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)
      node.start_warm!
      expect(node.status).to eq("starting")
    end

    it "transitions from starting to ready via mark_ready" do
      node = create(:worker_node, :starting, cloud_provider: cloud_provider)
      node.mark_ready!
      expect(node.status).to eq("ready")
    end

    it "can terminate from warm_stopped" do
      node = create(:worker_node, :warm_stopped, cloud_provider: cloud_provider)
      node.terminate!
      expect(node.status).to eq("terminated")
    end

    it "can terminate from starting" do
      node = create(:worker_node, :starting, cloud_provider: cloud_provider)
      node.terminate!
      expect(node.status).to eq("terminated")
    end

    it "cannot start_warm from ready" do
      node = create(:worker_node, :ready, cloud_provider: cloud_provider)
      expect { node.start_warm! }.to raise_error(AASM::InvalidTransition)
    end
  end

  # ─── ProjectsController intent hook ─────────────────────────────

  describe "ProjectsController#new intent detection", type: :request do
    let(:user) { create(:user, :active_subscriber) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }

    before do
      login_as user, scope: :user
    end

    it "enqueues IntentDetectionJob when visiting new project page" do
      expect { get new_project_path }.to have_enqueued_job(IntentDetectionJob)
    end
  end
end
