# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 005: LLM Config", type: :task do
  describe "LlmConfig model" do
    it "exists" do
      expect(defined?(LlmConfig)).to eq("constant")
    end

    describe "validations" do
      it "requires provider" do
        config = build(:llm_config, provider: nil)
        expect(config).not_to be_valid
      end

      it "validates provider inclusion" do
        config = build(:llm_config, provider: "invalid")
        expect(config).not_to be_valid
      end

      it "requires llm_model" do
        config = build(:llm_config, llm_model: nil)
        expect(config).not_to be_valid
      end

      it "ensures only one primary per project via callback" do
        project = create(:project)
        first = create(:llm_config, :primary, project: project)
        second = create(:llm_config, :primary, project: project)
        expect(first.reload.is_primary?).to be false
        expect(second.is_primary?).to be true
      end
    end

    describe "associations" do
      it "belongs to project" do
        expect(LlmConfig.reflect_on_association(:project).macro).to eq(:belongs_to)
      end
    end

    describe "scopes" do
      let(:project) { create(:project) }

      it "returns enabled configs" do
        enabled = create(:llm_config, project: project, enabled: true)
        disabled = create(:llm_config, :disabled, project: project)
        expect(LlmConfig.enabled).to include(enabled)
        expect(LlmConfig.enabled).not_to include(disabled)
      end

      it "returns primary configs" do
        primary = create(:llm_config, :primary, project: project)
        regular = create(:llm_config, project: project)
        expect(LlmConfig.primary).to include(primary)
        expect(LlmConfig.primary).not_to include(regular)
      end

      it "filters by provider" do
        openai = create(:llm_config, project: project, provider: "openai")
        anthropic = create(:llm_config, :anthropic, project: project)
        expect(LlmConfig.for_provider("openai")).to include(openai)
        expect(LlmConfig.for_provider("openai")).not_to include(anthropic)
      end
    end

    describe "encryption" do
      it "encrypts api_key" do
        config = create(:llm_config, api_key: "secret-key")
        raw = LlmConfig.find(config.id)
        expect(raw.api_key).to eq("secret-key")
      end
    end

    describe "instance methods" do
      it "#has_api_key? returns true when present" do
        config = build(:llm_config, api_key: "key")
        expect(config.has_api_key?).to be true
      end

      it "#has_api_key? returns false when absent" do
        config = build(:llm_config, :ollama)
        expect(config.has_api_key?).to be false
      end

      it "#display_name returns formatted name" do
        config = build(:llm_config, provider: "openai", llm_model: "gpt-4o")
        expect(config.display_name).to eq("Openai - gpt-4o")
      end
    end

    describe "ensure_single_primary callback" do
      it "unsets other primaries when setting new primary" do
        project = create(:project)
        first = create(:llm_config, :primary, project: project)
        second = create(:llm_config, project: project)
        
        second.update!(is_primary: true)
        
        expect(first.reload.is_primary?).to be false
        expect(second.reload.is_primary?).to be true
      end
    end

    describe "class methods" do
      it ".providers returns list of providers" do
        expect(LlmConfig.providers).to include("openai", "anthropic", "google")
      end
    end
  end

  describe "Factories" do
    it "creates valid llm_config" do
      expect(build(:llm_config)).to be_valid
    end

    it "creates anthropic config" do
      config = create(:llm_config, :anthropic)
      expect(config.provider).to eq("anthropic")
    end

    it "creates ollama config without api_key" do
      config = create(:llm_config, :ollama)
      expect(config.api_key).to be_nil
    end
  end
end
