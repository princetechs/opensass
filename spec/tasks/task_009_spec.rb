# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 009: Container Lifecycle", type: :task do
  let(:client) { mock_docker_client }

  before do
    stub_container_lifecycle(client)
  end

  describe "Containers::Launcher" do
    it "exists" do
      expect(defined?(Containers::Launcher)).to eq("constant")
    end

    describe ".call" do
      let(:container) { create(:container, status: "created") }

      it "starts a created container" do
        result = Containers::Launcher.call(container: container)

        expect(result.success?).to be true
        expect(container.reload.running?).to be true
      end

      it "starts a stopped container" do
        container.update!(status: "stopped")
        
        result = Containers::Launcher.call(container: container)

        expect(result.success?).to be true
        expect(container.reload.running?).to be true
      end

      it "updates project status" do
        container.project.update!(status: "provisioning")
        
        Containers::Launcher.call(container: container)

        expect(container.project.reload.running?).to be true
      end

      it "fails for already running container without restart flag" do
        container.update!(status: "running")
        
        result = Containers::Launcher.call(container: container)

        expect(result.failure?).to be true
      end

      it "restarts running container with restart flag" do
        container.update!(status: "running", started_at: 1.hour.ago)
        
        result = Containers::Launcher.call(container: container, restart: true)

        expect(result.success?).to be true
        expect(container.reload.running?).to be true
      end
    end
  end

  describe "Containers::Stopper" do
    it "exists" do
      expect(defined?(Containers::Stopper)).to eq("constant")
    end

    describe ".call" do
      let(:container) { create(:container, :running) }

      it "stops a running container" do
        result = Containers::Stopper.call(container: container)

        expect(result.success?).to be true
        expect(container.reload.stopped?).to be true
      end

      it "updates project status" do
        container.project.update!(status: "running")
        
        Containers::Stopper.call(container: container)

        expect(container.project.reload.stopped?).to be true
      end

      it "fails for non-running container" do
        container.update!(status: "stopped")
        
        result = Containers::Stopper.call(container: container)

        expect(result.failure?).to be true
      end
    end
  end

  describe "Containers::Destroyer" do
    it "exists" do
      expect(defined?(Containers::Destroyer)).to eq("constant")
    end

    describe ".call" do
      let(:container) { create(:container, status: "stopped") }

      it "removes a stopped container" do
        result = Containers::Destroyer.call(container: container)

        expect(result.success?).to be true
        expect(container.reload.removed?).to be true
      end

      it "stops and removes a running container" do
        container.update!(status: "running", started_at: 1.hour.ago)
        
        result = Containers::Destroyer.call(container: container)

        expect(result.success?).to be true
        expect(container.reload.removed?).to be true
      end

      it "handles nil container gracefully" do
        result = Containers::Destroyer.call(container: nil)

        expect(result.success?).to be true
      end

      it "supports force removal" do
        result = Containers::Destroyer.call(container: container, force: true)

        expect(result.success?).to be true
        expect(client).to have_received(:remove).with(container.docker_id, force: true)
      end
    end
  end
end
