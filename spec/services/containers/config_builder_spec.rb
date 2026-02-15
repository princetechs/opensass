# frozen_string_literal: true

require "rails_helper"

RSpec.describe Containers::ConfigBuilder do
  let(:user) { create(:user, :active_subscriber) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
  let(:project) { create(:project, tenant: tenant, created_by: user) }

  subject(:builder) { described_class.new(project: project, user: user) }

  describe "#call" do
    context "with Claude Max token (anthropic_subscription)" do
      before do
        user.user_api_keys.create!(provider: "anthropic_subscription", api_key: "sk-ant-oat01-testtoken123")
      end

      it "generates config with auth profiles" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["auth"]["profiles"]["anthropic:claudemax"]["provider"]).to eq("anthropic")
        expect(config["auth"]["profiles"]["anthropic:claudemax"]["mode"]).to eq("token")
      end

      it "generates auth-profiles.json with token" do
        result = builder.call
        auth = JSON.parse(result[:auth_profiles_json])

        expect(auth["profiles"]["anthropic:claudemax"]["token"]).to eq("sk-ant-oat01-testtoken123")
        expect(auth["profiles"]["anthropic:claudemax"]["type"]).to eq("token")
      end

      it "sets model to claude-sonnet-4" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["agents"]["defaults"]["model"]["primary"]).to include("claude-sonnet-4")
      end

      it "does not put token in env keys" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["env"]).to be_nil
      end
    end

    context "with regular Anthropic API key" do
      before do
        user.user_api_keys.create!(provider: "anthropic", api_key: "sk-ant-api-regularkey")
      end

      it "puts key in env" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["env"]["ANTHROPIC_API_KEY"]).to eq("sk-ant-api-regularkey")
      end

      it "does not generate auth-profiles" do
        result = builder.call
        expect(result[:auth_profiles_json]).to be_nil
      end
    end

    context "with Telegram bot token" do
      before do
        project.update!(settings: { "telegram_bot_token" => "123456:ABC-DEF" })
        user.user_api_keys.create!(provider: "anthropic", api_key: "sk-ant-api-key")
      end

      it "includes Telegram channel config" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["channels"]["telegram"]["enabled"]).to be true
        expect(config["channels"]["telegram"]["botToken"]).to eq("123456:ABC-DEF")
      end

      it "enables Telegram plugin" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["plugins"]["entries"]["telegram"]["enabled"]).to be true
      end
    end

    context "gateway config" do
      before do
        user.user_api_keys.create!(provider: "anthropic", api_key: "sk-key")
      end

      it "sets bind to lan" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["gateway"]["bind"]).to eq("lan")
      end

      it "sets trustedProxies to exact IPs" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["gateway"]["trustedProxies"]).to eq(["172.17.0.1", "127.0.0.1"])
      end

      it "includes gateway token" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["gateway"]["auth"]["token"]).to eq(project.gateway_token)
      end

      it "disables controlUi by default" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["gateway"]["controlUi"]["enabled"]).to be false
      end

      it "enables controlUi with allowInsecureAuth when webchat enabled" do
        project.settings = (project.settings || {}).merge("webchat_enabled" => true)
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["gateway"]["controlUi"]["allowInsecureAuth"]).to be true
      end

      it "does NOT include commands key" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["gateway"]).not_to have_key("commands")
      end
    end

    context "with OpenAI key" do
      before do
        user.user_api_keys.create!(provider: "openai", api_key: "sk-openai-key")
      end

      it "sets model to openai/gpt-4o" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["agents"]["defaults"]["model"]["primary"]).to eq("openai/gpt-4o")
      end
    end

    context "with OpenAI Codex subscription token" do
      before do
        user.user_api_keys.create!(provider: "openai_codex", api_key: "sk-codex-token")
      end

      it "generates auth profile for openai-codex" do
        result = builder.call
        config = JSON.parse(result[:config_json])

        expect(config["auth"]["profiles"]["openai:codex"]["provider"]).to eq("openai-codex")
        expect(config["auth"]["profiles"]["openai:codex"]["mode"]).to eq("token")
      end

      it "generates auth-profiles.json with codex token" do
        result = builder.call
        auth = JSON.parse(result[:auth_profiles_json])

        expect(auth["profiles"]["openai:codex"]["token"]).to eq("sk-codex-token")
      end
    end
  end
end
