# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 007: Docker Client", type: :task do
  describe "Docker::Client" do
    it "exists" do
      expect(defined?(Docker::Client)).to eq("constant")
    end

    describe ".instance" do
      it "returns singleton instance" do
        Docker::Client.reset!
        client1 = Docker::Client.instance
        client2 = Docker::Client.instance
        expect(client1).to eq(client2)
      end
    end

    describe "container operations" do
      let(:client) { mock_docker_client }
      let(:container_id) { SecureRandom.hex(32) }

      before do
        stub_container_create(client, container_id: container_id)
        stub_container_lifecycle(client)
        stub_container_status(client)
        stub_container_logs(client)
      end

      describe "#create_container" do
        it "creates container with given config" do
          container = client.create_container(
            name: "test-container",
            image: "nginx:latest",
            env: { "FOO" => "bar" },
            ports: { "80/tcp" => 8080 }
          )
          expect(container.id).to eq(container_id)
        end
      end

      describe "#start" do
        it "starts container" do
          expect(client.start(container_id)).to be true
        end
      end

      describe "#stop" do
        it "stops container" do
          expect(client.stop(container_id)).to be true
        end
      end

      describe "#remove" do
        it "removes container" do
          expect(client.remove(container_id)).to be true
        end
      end

      describe "#status" do
        it "returns container status" do
          status = client.status(container_id)
          expect(status[:status]).to eq("running")
          expect(status[:running]).to be true
        end
      end

      describe "#logs" do
        it "returns container logs" do
          logs = client.logs(container_id, tail: 50)
          expect(logs).to eq("test logs")
        end
      end

      describe "#container_exists?" do
        it "returns true when container exists" do
          expect(client.container_exists?(container_id)).to be true
        end
      end
    end

    describe "image operations" do
      let(:client) { mock_docker_client }

      before do
        stub_image_operations(client)
      end

      describe "#image_exists?" do
        it "returns true when image exists" do
          expect(client.image_exists?("nginx:latest")).to be true
        end
      end

      describe "#pull_image" do
        it "pulls image" do
          expect(client.pull_image("nginx:latest")).to be true
        end
      end
    end

    describe "#healthy?" do
      it "returns health status" do
        client = mock_docker_client
        expect(client.healthy?).to be true
      end
    end
  end

  describe "Docker::DockerError" do
    it "exists as custom error class" do
      expect(defined?(Docker::DockerError)).to eq("constant")
      expect(Docker::DockerError.superclass).to eq(StandardError)
    end
  end

  describe "DockerMockHelpers" do
    it "provides mock_docker_client" do
      expect(respond_to?(:mock_docker_client)).to be true
    end

    it "provides stub_container_create" do
      expect(respond_to?(:stub_container_create)).to be true
    end

    it "provides stub_container_lifecycle" do
      expect(respond_to?(:stub_container_lifecycle)).to be true
    end
  end
end
