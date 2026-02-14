require 'rails_helper'

RSpec.describe "Task 033: Live Config Update", type: :request do
  let(:user) { create(:user, :active_subscriber) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
  let(:project) { create(:project, tenant: tenant, status: "running", created_by: user, 
                          settings: { "telegram_bot_token" => "old_token" }) }
  let!(:container) { create(:container, project: project, status: "running") }

  before do
    user.user_api_keys.create!(provider: "anthropic_subscription", api_key: "sk-ant-old-key")
    # Mock the ConfigUpdater to avoid actual docker calls
    allow(Containers::ConfigUpdater).to receive(:call).and_return(true)
  end

  describe "PATCH /projects/:id/update_settings" do
    before { login_as user, scope: :user }
    
    it "updates the telegram bot token" do
      patch update_settings_project_path(project), params: { telegram_bot_token: "new_bot_token" }
      project.reload
      expect(project.settings["telegram_bot_token"]).to eq("new_bot_token")
      expect(response).to redirect_to(project_path(project))
    end

    it "updates the API key" do
      patch update_settings_project_path(project), params: { 
        api_key_provider: "anthropic", api_key_value: "sk-ant-new-key" 
      }
      expect(user.user_api_keys.last.api_key).to eq("sk-ant-new-key")
      expect(response).to redirect_to(project_path(project))
    end

    it "shows success notice when container is running" do
      patch update_settings_project_path(project), params: { telegram_bot_token: "new_token" }
      expect(flash[:notice]).to include("updated")
      expect(flash[:notice]).to include("restarted")
    end

    it "shows saved notice when container is not running" do
      container.update!(status: "stopped")
      patch update_settings_project_path(project), params: { telegram_bot_token: "new_token" }
      expect(flash[:notice]).to include("saved")
      expect(flash[:notice]).to include("next start")
    end

    it "rejects empty submissions" do
      patch update_settings_project_path(project), params: {}
      expect(response).to redirect_to(project_path(project))
      expect(flash[:alert]).to be_present
      expect(flash[:alert]).to include("No changes provided")
    end

    it "calls ConfigUpdater when container is running and changes made" do
      expect(Containers::ConfigUpdater).to receive(:call).with(project: project).and_return(true)
      
      patch update_settings_project_path(project), params: { telegram_bot_token: "new_token" }
    end

    it "does not call ConfigUpdater when container is not running" do
      container.update!(status: "stopped")
      
      expect(Containers::ConfigUpdater).not_to receive(:call)
      
      patch update_settings_project_path(project), params: { telegram_bot_token: "new_token" }
    end

    it "updates both API key and telegram token in one request" do
      patch update_settings_project_path(project), params: { 
        api_key_provider: "openai", 
        api_key_value: "sk-new-openai-key",
        telegram_bot_token: "new_bot_token" 
      }
      
      project.reload
      expect(project.settings["telegram_bot_token"]).to eq("new_bot_token")
      expect(user.user_api_keys.last.api_key).to eq("sk-new-openai-key")
      expect(user.user_api_keys.last.provider).to eq("openai")
    end

    it "uses anthropic_subscription as default provider when not specified" do
      patch update_settings_project_path(project), params: { api_key_value: "sk-ant-new" }
      
      key = user.user_api_keys.find_by(provider: "anthropic_subscription")
      expect(key.api_key).to eq("sk-ant-new")
    end

    it "enables the API key when updating" do
      key = user.user_api_keys.create!(provider: "openai", api_key: "old-key", enabled: false)
      
      patch update_settings_project_path(project), params: { 
        api_key_provider: "openai", 
        api_key_value: "new-key" 
      }
      
      key.reload
      expect(key.enabled).to be true
      expect(key.api_key).to eq("new-key")
    end
  end

  describe "Project show page" do
    before { login_as user, scope: :user }
    
    it "shows settings section" do
      get project_path(project)
      expect(response.body).to include("Settings")
      expect(response.body).to include("AI Provider & Key")
      expect(response.body).to include("Telegram Bot Token")
    end

    it "shows current API key masked" do
      get project_path(project)
      expect(response.body).to include("...#{user.user_api_keys.first.api_key.last(8)}")
    end

    it "shows current telegram token masked" do
      get project_path(project)
      expect(response.body).to include("...#{project.settings['telegram_bot_token'].last(8)}")
    end

    it "includes all provider options" do
      get project_path(project)
      expect(response.body).to include("anthropic_subscription")
      expect(response.body).to include("anthropic")
      expect(response.body).to include("openai")
      expect(response.body).to include("google")
      expect(response.body).to include("openai_codex")
    end

    it "includes the update_settings form" do
      get project_path(project)
      expect(response.body).to include("update_settings")
      expect(response.body).to include("Save & Apply")
    end

    it "shows restart warning" do
      get project_path(project)
      expect(response.body).to include("Container will restart")
      expect(response.body).to include("10s downtime")
    end
  end

  describe "Routes" do
    it "has the update_settings route" do
      expect(Rails.application.routes.recognize_path("/projects/#{project.id}/update_settings", method: :patch)).to include(
        controller: "projects",
        action: "update_settings",
        id: project.id.to_s
      )
    end
  end
end