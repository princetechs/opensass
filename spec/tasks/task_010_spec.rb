# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 010: Health Monitoring", type: :task do
  let(:client) { mock_docker_client }

  before do
    stub_container_lifecycle(client)
    stub_container_status(client)
    
    # Mock shell commands used by HealthChecker
    allow_any_instance_of(Containers::HealthChecker).to receive(:`).with(/docker inspect/).and_return("true\n")
    allow_any_instance_of(Containers::HealthChecker).to receive(:`).with(/curl/).and_return("200")
  end

  describe "Containers::HealthChecker" do
    it "exists" do
      expect(defined?(Containers::HealthChecker)).to eq("constant")
    end

    describe ".call" do
      let(:container) { create(:container, :running) }

      it "checks container health" do
        result = Containers::HealthChecker.call(container: container)

        expect(result.success?).to be true
        expect(result.data[:health]).to eq("healthy")
      end

      it "updates container health status" do
        Containers::HealthChecker.call(container: container)

        expect(container.reload.health_status).to eq("healthy")
        expect(container.last_health_check).to be_present
      end

      it "fails for non-running container" do
        container.update!(status: "stopped")

        result = Containers::HealthChecker.call(container: container)

        expect(result.failure?).to be true
      end

      it "handles docker reporting stopped container" do
        stub_container_status(client, status: "exited", running: false)
        
        # Mock docker inspect to return false (container not running)
        allow_any_instance_of(Containers::HealthChecker).to receive(:`).with(/docker inspect/).and_return("false\n")

        Containers::HealthChecker.call(container: container)

        expect(container.reload.stopped?).to be true
      end
    end
  end

  describe "ContainerHealthJob" do
    it "exists" do
      expect(defined?(ContainerHealthJob)).to eq("constant")
    end

    describe "#perform" do
      let(:container) { create(:container, :running) }

      it "checks container health" do
        expect {
          ContainerHealthJob.perform_now(container.id)
        }.to change { container.reload.last_health_check }
      end

      it "schedules next check for running container" do
        expect {
          ContainerHealthJob.perform_now(container.id)
        }.to have_enqueued_job(ContainerHealthJob)
      end

      it "does not schedule for stopped container" do
        container.update!(status: "stopped")

        expect {
          ContainerHealthJob.perform_now(container.id)
        }.not_to have_enqueued_job(ContainerHealthJob)
      end

      it "handles missing container gracefully" do
        expect {
          ContainerHealthJob.perform_now(999999)
        }.not_to raise_error
      end
    end
  end

  describe "ContainerCleanupJob" do
    it "exists" do
      expect(defined?(ContainerCleanupJob)).to eq("constant")
    end

    describe "#perform" do
      it "cleans up old stopped containers" do
        old_container = create(:container, :old_stopped)

        ContainerCleanupJob.perform_now

        expect(old_container.reload.removed?).to be true
      end

      it "does not clean recently stopped containers" do
        recent = create(:container, :stopped)

        ContainerCleanupJob.perform_now

        expect(recent.reload.stopped?).to be true
      end

      it "removes old removed container records" do
        old_removed = create(:container, status: "removed", updated_at: 31.days.ago)
        recent_removed = create(:container, status: "removed", updated_at: 1.day.ago)

        ContainerCleanupJob.perform_now

        expect(Container.exists?(old_removed.id)).to be false
        expect(Container.exists?(recent_removed.id)).to be true
      end
    end
  end
end
