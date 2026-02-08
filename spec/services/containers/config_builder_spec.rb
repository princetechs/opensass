# frozen_string_literal: true

require "rails_helper"

RSpec.describe Containers::ConfigBuilder do
  let(:project) { create(:project) }
  let(:user) { create(:user) }
  let(:service) { described_class.new(project: project, user: user) }

  describe "#call" do
    it "returns valid JSON" do
      json = service.call
      expect { JSON.parse(json) }.not_to raise_error
    end

    it "includes gateway configuration" do
      json = service.call
      config = JSON.parse(json)

      expect(config["gateway"]["mode"]).to eq("remote") # Default config
      expect(config["gateway"]["auth"]["token"]).to eq(project.gateway_token)
    end

    it "includes API keys from user" do
      UserApiKey.create!(user: user, provider: "openai", api_key: "sk-user-key")

      json = service.call
      config = JSON.parse(json)

      expect(config["env"]["OPENAI_API_KEY"]).to eq("sk-user-key")
    end

    it "prioritizes user keys over project keys" do
      UserApiKey.create!(user: user, provider: "openai", api_key: "sk-user-key")
      create(:llm_config, project: project, provider: "openai", api_key: "sk-project-key")

      json = service.call
      config = JSON.parse(json)

      expect(config["env"]["OPENAI_API_KEY"]).to eq("sk-user-key")
    end
  end
end
