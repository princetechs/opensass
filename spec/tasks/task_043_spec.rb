# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 043: Discord Channel Support" do
  let(:tenant) { create(:tenant) }
  let(:user) { create(:user, email: "test043@gmail.com") }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }

  describe "ConfigBuilder — Discord channel" do
    let(:project) { Project.create!(name: "Discord Test", tenant: tenant, created_by: user, server_plan: ServerPlan.all.first.id) }

    it "includes discord channel config when discord_bot_token is set" do
      project.update!(settings: { "discord_bot_token" => "MTIzNDU2.test.token" })
      
      result = Containers::ConfigBuilder.new(project: project, user: user).call
      config = JSON.parse(result[:config_json], symbolize_names: true)
      
      expect(config.dig(:channels, :discord, :enabled)).to eq(true)
      expect(config.dig(:channels, :discord, :token)).to eq("MTIzNDU2.test.token")
    end

    it "includes discord in plugins entries" do
      project.update!(settings: { "discord_bot_token" => "MTIzNDU2.test.token" })
      
      result = Containers::ConfigBuilder.new(project: project, user: user).call
      config = JSON.parse(result[:config_json], symbolize_names: true)
      
      expect(config.dig(:plugins, :entries, :discord, :enabled)).to eq(true)
    end

    it "does not include discord when no token set" do
      project.update!(settings: {})
      
      result = Containers::ConfigBuilder.new(project: project, user: user).call
      config = JSON.parse(result[:config_json], symbolize_names: true)
      
      expect(config.dig(:channels, :discord)).to be_nil
    end

    it "supports both telegram and discord simultaneously" do
      project.update!(settings: {
        "telegram_bot_token" => "123456:ABC-token",
        "discord_bot_token" => "MTIzNDU2.discord.token"
      })
      
      result = Containers::ConfigBuilder.new(project: project, user: user).call
      config = JSON.parse(result[:config_json], symbolize_names: true)
      
      expect(config.dig(:channels, :telegram, :enabled)).to eq(true)
      expect(config.dig(:channels, :telegram, :botToken)).to eq("123456:ABC-token")
      expect(config.dig(:channels, :discord, :enabled)).to eq(true)
      expect(config.dig(:channels, :discord, :token)).to eq("MTIzNDU2.discord.token")
    end
  end

  describe "SettingsUpdater — Discord token" do
    let(:project) { Project.create!(name: "Settings Test", tenant: tenant, created_by: user, server_plan: ServerPlan.all.first.id) }

    it "saves discord bot token to project settings" do
      result = Projects::SettingsUpdater.call(
        project: project,
        current_user: user,
        settings_params: { discord_bot_token: "MTIzNDU2.new.token" }
      )

      expect(result.success?).to eq(true)
      project.reload
      expect(project.settings["discord_bot_token"]).to eq("MTIzNDU2.new.token")
    end
  end

  describe "Project settings — Discord storage" do
    it "stores discord_bot_token in project settings" do
      project = Project.create!(
        name: "Storage Test",
        tenant: tenant,
        created_by: user,
        server_plan: ServerPlan.all.first.id,
        settings: { "discord_bot_token" => "MTIzNDU2.storage.token" }
      )
      
      expect(project.settings["discord_bot_token"]).to eq("MTIzNDU2.storage.token")
    end
  end
end
