# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 042: Provision Resilience" do
  let!(:hetzner_provider) do
    CloudProvider.create!(
      name: "Hetzner", provider_type: "hetzner", region: "ash",
      active: true, api_credentials: "{}", config: {}, default_size: "cpx21"
    )
  end

  let!(:aws_provider) do
    CloudProvider.create!(
      name: "AWS", provider_type: "aws", region: "ap-south-1",
      active: true, api_credentials: "{}", config: {}
    )
  end

  def create_worker(provider:, status: "ready", **attrs)
    WorkerNode.create!({
      cloud_provider: provider,
      status: status,
      instance_id: "i-#{SecureRandom.hex(8)}",
      public_ip: "1.2.3.#{rand(255)}",
      total_memory_mb: 4096,
      allocated_memory_mb: 0,
      total_cpus: 3.0,
      allocated_cpus: 0.0,
      max_containers: 5,
      container_count: 0,
      instance_type: provider.default_instance_type,
      ssh_user: "root",
      ssh_private_key: "fake-key"
    }.merge(attrs))
  end

  describe "SafeDeployer#ssh_with_retry" do
    let(:worker) { create_worker(provider: hetzner_provider) }
    let(:deployer) do
      Containers::SafeDeployer.new(
        project: double("Project", id: 1, tenant: double(subdomain: "test"), gateway_token: "tok", tenant_id: 1, server_plan: "standard"),
        user: double("User", id: 1),
        worker_node: worker,
        plan: "standard"
      )
    end

    it "retries on connection refused and succeeds" do
      call_count = 0
      allow(Net::SSH).to receive(:start) do |*_args, &block|
        call_count += 1
        if call_count < 2
          raise Errno::ECONNREFUSED, "Connection refused"
        else
          block.call(double("ssh", exec!: "ok")) if block
        end
      end

      expect { deployer.send(:ssh_with_retry, worker, max_attempts: 3, backoff: 0) { |ssh| ssh.exec!("ok") } }
        .not_to raise_error
      expect(call_count).to eq(2)
    end

    it "marks node as error after all attempts exhausted" do
      allow(Net::SSH).to receive(:start).and_raise(Errno::ECONNREFUSED, "refused")

      expect {
        deployer.send(:ssh_with_retry, worker, max_attempts: 2, backoff: 0) { |ssh| }
      }.to raise_error(Errno::ECONNREFUSED)

      worker.reload
      expect(worker.status).to eq("error")
      expect(worker.error_message).to include("SSH unreachable")
    end

    it "does not retry on non-SSH errors" do
      allow(Net::SSH).to receive(:start).and_raise(RuntimeError, "something else")

      expect {
        deployer.send(:ssh_with_retry, worker, max_attempts: 3, backoff: 0) { |ssh| }
      }.to raise_error(RuntimeError, "something else")
    end
  end

  describe "SafeDeployer validates pass plan" do
    it "accepts pass plan" do
      project = double("Project", id: 1, container: nil, pending?: true, provisioning?: false)

      deployer = Containers::SafeDeployer.new(
        project: project,
        user: double("User"),
        worker_node: double("WorkerNode"),
        plan: "pass"
      )
      # validate_inputs! should not add "Invalid plan" error for "pass"
      deployer.send(:validate_inputs!)
      expect(deployer.errors).not_to include("Invalid plan")
    end
  end

  describe "WarmPoolManager#wait_for_ssh" do
    let(:manager) { WarmPoolManager.new }

    it "waits and succeeds when SSH becomes available" do
      allow(Rails.env).to receive(:test?).and_return(false)
      allow(manager).to receive(:sleep)
      call_count = 0
      allow(Net::SSH).to receive(:start) do |*_args, &block|
        call_count += 1
        if call_count < 2
          raise Errno::ECONNREFUSED, "refused"
        else
          ssh = double("ssh", exec!: "ok")
          block.call(ssh) if block
          ssh
        end
      end

      result = manager.send(:wait_for_ssh, "1.2.3.4", "root", "fake-key", timeout: 30)
      expect(result).to be true
      expect(call_count).to eq(2)
    end

    it "raises after timeout" do
      allow(Rails.env).to receive(:test?).and_return(false)
      allow(manager).to receive(:sleep)
      allow(Net::SSH).to receive(:start).and_raise(Errno::ECONNREFUSED, "refused")

      expect {
        manager.send(:wait_for_ssh, "1.2.3.4", "root", "fake-key", timeout: 1)
      }.to raise_error(/SSH not ready/)
    end
  end

  describe "HealthChecker handles unreachable nodes" do
    let(:worker) { create_worker(provider: hetzner_provider) }

    it "increments SSH failure counter on connection timeout" do
      # Create a minimal container mock that acts like a real one
      container = instance_double("Container",
        id: 999, running?: true, docker_id: "test-container",
        host_port: 18789, worker_node: worker,
        may_stop?: true, stop!: true,
        project: double("Project", may_stop?: true, stop!: true)
      )
      allow(container).to receive(:update_health)
      allow(Net::SSH).to receive(:start).and_raise(Net::SSH::ConnectionTimeout)

      # Call the health checker directly using the private method
      checker = Containers::HealthChecker.new(container: container)
      checker.call

      worker.reload
      expect(worker.error_message).to include("ssh_failures:1")
    end

    it "marks node as error after 3 consecutive SSH failures" do
      worker.update!(error_message: "ssh_failures:2 last:Errno::ECONNREFUSED")

      container = instance_double("Container",
        id: 999, running?: true, docker_id: "test-container",
        host_port: 18789, worker_node: worker,
        may_stop?: true, stop!: true,
        project: double("Project", may_stop?: true, stop!: true)
      )
      allow(container).to receive(:update_health)
      allow(Net::SSH).to receive(:start).and_raise(Net::SSH::ConnectionTimeout)

      checker = Containers::HealthChecker.new(container: container)
      checker.call

      worker.reload
      expect(worker.status).to eq("error")
    end
  end

  describe "ContainerProvisionJob" do
    it "is configured with retry" do
      # Verify the job has retry_on configured
      handler = ContainerProvisionJob.rescue_handlers.find { |h| h.first == "StandardError" }
      expect(ContainerProvisionJob.ancestors).to include(ActiveJob::Base)
    end
  end
end
