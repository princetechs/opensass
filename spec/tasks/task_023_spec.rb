# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 023: User-Level API Keys", type: :task do
  describe "UserApiKey model" do
    it "exists" do
      expect(defined?(UserApiKey)).to eq("constant")
    end

    it "encrypts api_key" do
      user = create(:user)
      key = UserApiKey.create!(user: user, provider: "openai", api_key: "sk-test-123")

      # Reload to ensure encryption works
      key.reload
      expect(key.api_key).to eq("sk-test-123")
    end

    it "validates unique provider per user" do
      user = create(:user)
      UserApiKey.create!(user: user, provider: "openai", api_key: "sk-test-1")

      duplicate = UserApiKey.new(user: user, provider: "openai", api_key: "sk-test-2")
      expect(duplicate).not_to be_valid
      expect(duplicate.errors[:provider]).to include("already has a key configured")
    end

    it "allows same provider for different users" do
      user1 = create(:user)
      user2 = create(:user)

      key1 = UserApiKey.create!(user: user1, provider: "openai", api_key: "sk-test-1")
      key2 = UserApiKey.new(user: user2, provider: "openai", api_key: "sk-test-2")

      expect(key2).to be_valid
    end

    it "validates provider inclusion" do
      user = create(:user)
      key = UserApiKey.new(user: user, provider: "invalid", api_key: "test")
      expect(key).not_to be_valid
    end

    describe "#masked_key" do
      it "masks the API key" do
        user = create(:user)
        key = UserApiKey.create!(user: user, provider: "openai", api_key: "sk-test-1234567890")
        expect(key.masked_key).to eq("sk-test-...7890")
      end
    end
  end

  describe "User#api_key_for" do
    it "returns user's API key for provider" do
      user = create(:user)
      UserApiKey.create!(user: user, provider: "anthropic", api_key: "sk-ant-123")

      expect(user.api_key_for("anthropic")).to eq("sk-ant-123")
    end

    it "returns nil when no key exists" do
      user = create(:user)
      expect(user.api_key_for("openai")).to be_nil
    end

    it "returns nil when key is disabled" do
      user = create(:user)
      UserApiKey.create!(user: user, provider: "openai", api_key: "sk-test", enabled: false)

      expect(user.api_key_for("openai")).to be_nil
    end
  end

  describe "Containers::ApiKeyResolver" do
    it "exists" do
      expect(defined?(Containers::ApiKeyResolver)).to eq("constant")
    end

    it "returns user key when both exist" do
      user = create(:user)
      UserApiKey.create!(user: user, provider: "openai", api_key: "user-key")

      project = create(:project)
      create(:llm_config, project: project, provider: "openai", api_key: "project-key", enabled: true)

      resolver = Containers::ApiKeyResolver.new(user: user, project: project)
      expect(resolver.resolve("openai")).to eq("user-key")
    end

    it "falls back to project key when no user key" do
      user = create(:user)
      project = create(:project)
      create(:llm_config, project: project, provider: "openai", api_key: "project-key", enabled: true)

      resolver = Containers::ApiKeyResolver.new(user: user, project: project)
      expect(resolver.resolve("openai")).to eq("project-key")
    end

    it "returns nil when no keys exist" do
      user = create(:user)
      project = create(:project)

      resolver = Containers::ApiKeyResolver.new(user: user, project: project)
      expect(resolver.resolve("openai")).to be_nil
    end

    it "returns all resolved keys" do
      user = create(:user)
      UserApiKey.create!(user: user, provider: "openai", api_key: "user-openai")
      UserApiKey.create!(user: user, provider: "anthropic", api_key: "user-anthropic")

      project = create(:project)

      resolver = Containers::ApiKeyResolver.new(user: user, project: project)
      keys = resolver.all_keys

      expect(keys["openai"]).to eq("user-openai")
      expect(keys["anthropic"]).to eq("user-anthropic")
    end
  end

  describe "Containers::Provisioner with user" do
    let(:user) { create(:user) }
    let(:project) { create(:project) }
    let(:client) { mock_docker_client }

    before do
      stub_container_create(client)
      stub_container_lifecycle(client)
      stub_image_operations(client)
      UserApiKey.create!(user: user, provider: "openai", api_key: "user-openai-key")
    end

    it "uses user API key in config" do
      Containers::Provisioner.call(project: project, user: user)

      expect(client).to have_received(:create_container) do |args|
        command = args[:command].last
        expect(command).to include("OPENAI_API_KEY")
        expect(command).to include("user-openai-key")
      end
    end
  end
end
