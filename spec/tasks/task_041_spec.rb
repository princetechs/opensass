# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 041: Hetzner Placement Fix" do
  let!(:aws_provider) do
    CloudProvider.create!(
      name: "AWS", provider_type: "aws", region: "ap-south-1",
      active: true, api_credentials: "{}", config: {}
    )
  end

  let!(:hetzner_provider) do
    CloudProvider.create!(
      name: "Hetzner", provider_type: "hetzner", region: "ash",
      active: true, api_credentials: "{}", config: {}, default_size: "cpx21"
    )
  end

  describe "CloudProvider scopes" do
    it ".platform returns active providers with no tenant" do
      tenant = Tenant.create!(name: "Test Tenant", subdomain: "test-tenant")
      tenant_provider = CloudProvider.create!(
        name: "Tenant", provider_type: "aws", region: "us-east-1",
        active: true, api_credentials: "{}", config: {},
        tenant_id: tenant.id
      )
      expect(CloudProvider.platform).to include(aws_provider, hetzner_provider)
      expect(CloudProvider.platform).not_to include(tenant_provider)
    end

    it ".prefer_hetzner orders hetzner before aws" do
      result = CloudProvider.platform.prefer_hetzner
      expect(result.first).to eq(hetzner_provider)
      expect(result.last).to eq(aws_provider)
    end
  end

  describe "CloudProvider#default_instance_type" do
    it "returns cpx21 for hetzner standard" do
      expect(hetzner_provider.default_instance_type).to eq("cpx21")
    end

    it "returns cpx31 for hetzner high-memory" do
      expect(hetzner_provider.default_instance_type(5000)).to eq("cpx31")
    end

    it "returns c7i-flex.large for aws standard" do
      expect(aws_provider.default_instance_type).to eq("c7i-flex.large")
    end

    it "returns m7i-flex.large for aws high-memory" do
      expect(aws_provider.default_instance_type(5000)).to eq("m7i-flex.large")
    end
  end

  describe "PlacementScheduler" do
    def create_ready_node(provider:, memory_free: 2000, cpus_free: 1.0)
      WorkerNode.create!(
        cloud_provider: provider,
        status: "ready",
        instance_id: "i-#{SecureRandom.hex(8)}",
        public_ip: "1.2.3.#{rand(255)}",
        total_memory_mb: memory_free + 500,
        allocated_memory_mb: 500,
        total_cpus: cpus_free + 0.5,
        allocated_cpus: 0.5,
        max_containers: 5,
        container_count: 0,
        instance_type: provider.default_instance_type
      )
    end

    context "when both Hetzner and AWS nodes have capacity" do
      it "prefers the Hetzner node" do
        aws_node = create_ready_node(provider: aws_provider, memory_free: 3000)
        hetzner_node = create_ready_node(provider: hetzner_provider, memory_free: 2000)

        result = Workers::PlacementScheduler.find_slot("standard")
        expect(result).to eq(hetzner_node)
      end
    end

    context "when only AWS has capacity" do
      it "falls back to AWS" do
        aws_node = create_ready_node(provider: aws_provider, memory_free: 2000)

        result = Workers::PlacementScheduler.find_slot("standard")
        expect(result).to eq(aws_node)
      end
    end
  end

  describe "WarmPoolManager" do
    let(:manager) { WarmPoolManager.new }

    describe "#claim_warm_instance!" do
      def create_warm_node(provider:)
        WorkerNode.create!(
          cloud_provider: provider,
          status: "warm_stopped",
          instance_id: "i-#{SecureRandom.hex(8)}",
          public_ip: "1.2.3.#{rand(255)}",
          total_memory_mb: 4096,
          allocated_memory_mb: 0,
          total_cpus: 2.0,
          allocated_cpus: 0.0,
          max_containers: 5,
          container_count: 0,
          instance_type: provider.default_instance_type
        )
      end

      context "when both Hetzner and AWS warm nodes exist" do
        it "prefers the Hetzner node" do
          aws_warm = create_warm_node(provider: aws_provider)
          hetzner_warm = create_warm_node(provider: hetzner_provider)

          cloud_mock = instance_double("Cloud::HetznerProvider")
          allow(Cloud::ProviderFactory).to receive(:for).with(hetzner_provider).and_return(cloud_mock)
          allow(cloud_mock).to receive(:start_server)
          allow(cloud_mock).to receive(:server_status).and_return({ status: "running", public_ip: "5.5.5.5" })

          result = manager.claim_warm_instance!
          expect(result).to eq(hetzner_warm)
          expect(result.status).to eq("ready")
        end
      end

      context "when only AWS warm node exists" do
        it "falls back to AWS" do
          aws_warm = create_warm_node(provider: aws_provider)

          cloud_mock = instance_double("Cloud::AwsProvider")
          allow(Cloud::ProviderFactory).to receive(:for).with(aws_provider).and_return(cloud_mock)
          allow(cloud_mock).to receive(:start_server)
          allow(cloud_mock).to receive(:server_status).and_return({ status: "running", public_ip: "3.3.3.3" })

          result = manager.claim_warm_instance!
          expect(result).to eq(aws_warm)
        end
      end

      context "when no warm nodes exist" do
        it "returns nil" do
          expect(manager.claim_warm_instance!).to be_nil
        end
      end
    end

    describe "#ensure_warm_pool!" do
      it "provisions a Hetzner instance when pool is empty" do
        expect_any_instance_of(WarmPoolManager).to receive(:provision_warm_instance!).and_call_original

        provisioner_mock = double("NodeProvisioner")
        worker = WorkerNode.create!(
          cloud_provider: hetzner_provider,
          status: "ready",
          instance_id: "hetz-123",
          public_ip: "5.5.5.5",
          total_memory_mb: 4096,
          allocated_memory_mb: 0,
          total_cpus: 3.0,
          allocated_cpus: 0.0,
          max_containers: 5,
          container_count: 0,
          instance_type: "cpx21"
        )

        allow(Workers::NodeProvisioner).to receive(:call)
          .with(cloud_provider: hetzner_provider, instance_type: "cpx21")
          .and_return(worker)

        cloud_mock = instance_double("Cloud::HetznerProvider")
        allow(Cloud::ProviderFactory).to receive(:for).with(hetzner_provider).and_return(cloud_mock)
        allow(cloud_mock).to receive(:stop_server)

        manager.ensure_warm_pool!

        expect(worker.reload.status).to eq("warm_stopped")
      end
    end
  end
end
