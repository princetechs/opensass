# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 008: Container Provisioner", type: :task do
  describe "Workers::PlacementScheduler" do
    it "exists" do
      expect(defined?(Workers::PlacementScheduler)).to eq("constant")
    end

    describe ".allocate_port" do
      let(:worker_node) { create(:worker_node) }
      
      it "returns a port in configured range" do
        port = Workers::PlacementScheduler.allocate_port(worker_node)
        expect((20000..30000)).to cover(port)
      end

      it "does not return used ports" do
        used_port = 20001
        create(:container, host_port: used_port, worker_node: worker_node)

        10.times do
          port = Workers::PlacementScheduler.allocate_port(worker_node)
          expect(port).not_to eq(used_port)
        end
      end
    end
  end

  describe "Containers::SafeDeployer" do
    it "exists" do
      expect(defined?(Containers::SafeDeployer)).to eq("constant")
    end

    let(:project) { create(:project) }
    let(:user) { create(:user) }
    let(:worker_node) { create(:worker_node) }
    let(:plan) { "standard" }
    let(:client) { mock_docker_client }

    before do
      container = stub_container_create(client)
      stub_container_lifecycle(client)
      stub_image_operations(client)

      # Mock file operations
      allow(FileUtils).to receive(:mkdir_p)
      allow(FileUtils).to receive(:chmod)
      allow(File).to receive(:write)
    end

    describe ".call" do
      it "creates container for project" do
        result = Containers::SafeDeployer.call(project: project, user: user, worker_node: worker_node, plan: plan)

        expect(result.success?).to be true
        expect(result.data).to be_a(Container)
        expect(project.reload.container).to be_present
      end

      it "allocates a port" do
        result = Containers::SafeDeployer.call(project: project, user: user, worker_node: worker_node, plan: plan)

        expect(result.data.host_port).to be_present
        expect((20000..30000)).to cover(result.data.host_port)
      end

      it "sets container to created status" do
        result = Containers::SafeDeployer.call(project: project, user: user, worker_node: worker_node, plan: plan)

        expect(result.data.status).to eq("created")
      end

      it "transitions project to provisioning" do
        Containers::SafeDeployer.call(project: project, user: user, worker_node: worker_node, plan: plan)

        expect(project.reload.running?).to be true
      end

      it "fails if project already has container" do
        create(:container, project: project)

        result = Containers::SafeDeployer.call(project: project, user: user, worker_node: worker_node, plan: plan)

        expect(result.failure?).to be true
        expect(result.errors).to include("Project already has a container")
      end

      it "fails if project is not pending" do
        project.update!(status: "running")

        result = Containers::SafeDeployer.call(project: project, user: user, worker_node: worker_node, plan: plan)

        expect(result.failure?).to be true
      end
    end

    describe "container naming" do
      it "creates unique container name" do
        result = Containers::SafeDeployer.call(project: project, user: user, worker_node: worker_node, plan: plan)

        expect(client).to have_received(:create_container).with(
          hash_including(name: /openclaw-.*-#{project.id}/)
        )
      end
    end

    describe "environment variables" do
      it "includes gateway token" do
        Containers::SafeDeployer.call(project: project, user: user, worker_node: worker_node, plan: plan)

        expect(client).to have_received(:create_container).with(
          hash_including(env: hash_including("OPENCLAW_GATEWAY_TOKEN" => project.gateway_token))
        )
      end

      it "generates config file for provider-specific API key when LLM config present" do
        create(:llm_config, project: project, provider: "openai", llm_model: "gpt-4o", api_key: "sk-test-key", enabled: true)

        expect(Containers::ConfigBuilder).to receive(:call).with(project: project, user: nil).and_call_original

        Containers::SafeDeployer.call(project: project, user: user, worker_node: worker_node, plan: plan)

        expect(File).to have_received(:write).with(
          satisfy { |path| path.to_s.end_with?("openclaw.json") },
          include('"OPENAI_API_KEY": "sk-test-key"')
        )
      end
    end
  end
end
