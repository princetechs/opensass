# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 008: Container Provisioner", type: :task do
  describe "Containers::PortAllocator" do
    it "exists" do
      expect(defined?(Containers::PortAllocator)).to eq("constant")
    end

    describe ".allocate" do
      it "returns a port in configured range" do
        port = Containers::PortAllocator.allocate
        expect(OpenSass.config.port_range).to cover(port)
      end

      it "does not return used ports" do
        used_port = OpenSass.config.port_range.first
        create(:container, host_port: used_port)

        10.times do
          port = Containers::PortAllocator.allocate
          expect(port).not_to eq(used_port)
        end
      end
    end
  end

  describe "Containers::Provisioner" do
    it "exists" do
      expect(defined?(Containers::Provisioner)).to eq("constant")
    end

    let(:project) { create(:project) }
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
        result = Containers::Provisioner.call(project: project)

        expect(result.success?).to be true
        expect(result.data).to be_a(Container)
        expect(project.reload.container).to be_present
      end

      it "allocates a port" do
        result = Containers::Provisioner.call(project: project)

        expect(result.data.host_port).to be_present
        expect(OpenSass.config.port_range).to cover(result.data.host_port)
      end

      it "sets container to created status" do
        result = Containers::Provisioner.call(project: project)

        expect(result.data.status).to eq("created")
      end

      it "transitions project to provisioning" do
        Containers::Provisioner.call(project: project)

        expect(project.reload.provisioning?).to be true
      end

      it "fails if project already has container" do
        create(:container, project: project)

        result = Containers::Provisioner.call(project: project)

        expect(result.failure?).to be true
        expect(result.errors).to include("Project already has a container")
      end

      it "fails if project is not pending" do
        project.update!(status: "running")

        result = Containers::Provisioner.call(project: project)

        expect(result.failure?).to be true
      end
    end

    describe "container naming" do
      it "creates unique container name" do
        result = Containers::Provisioner.call(project: project)

        expect(client).to have_received(:create_container).with(
          hash_including(name: /openclaw-.*-#{project.id}/)
        )
      end
    end

    describe "environment variables" do
      it "includes gateway token" do
        Containers::Provisioner.call(project: project)

        expect(client).to have_received(:create_container).with(
          hash_including(env: hash_including("OPENCLAW_GATEWAY_TOKEN" => project.gateway_token))
        )
      end

      it "generates config file for provider-specific API key when LLM config present" do
        create(:llm_config, project: project, provider: "openai", llm_model: "gpt-4o", api_key: "sk-test-key", enabled: true)

        expect(Containers::ConfigBuilder).to receive(:call).with(project: project, user: nil).and_call_original

        Containers::Provisioner.call(project: project)

        expect(File).to have_received(:write).with(
          satisfy { |path| path.to_s.end_with?("openclaw.json") },
          include('"OPENAI_API_KEY": "sk-test-key"')
        )
      end
    end
  end
end
