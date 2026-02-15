# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Project show page UI", type: :request do
  let(:user) { create(:user, :active_subscriber) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
  let(:project) { create(:project, tenant: tenant, status: "running", created_by: user,
                          server_plan: "standard",
                          settings: { "telegram_bot_token" => "123:ABC" },
                          subscription_status: "active") }
  let!(:container) { create(:container, :running, project: project) }

  before do
    login_as user, scope: :user
  end

  describe "Server Plan card" do
    it "shows plan info" do
      get project_path(project)
      expect(response.body).to include("Server Plan")
    end

    it "shows cancel button inline in plan card for active subscription" do
      get project_path(project)
      expect(response.body).to include("Cancel Plan")
    end

    it "shows reactivate button for cancelled subscription" do
      project.update!(subscription_status: "cancelled")
      get project_path(project)
      expect(response.body).to include("Reactivate")
    end

    it "does not show a separate Subscription card" do
      get project_path(project)
      # The old separate "Subscription" h3 card should be gone
      # Cancel is now inline in the plan card
      expect(response.body).not_to match(/<h3[^>]*>Subscription<\/h3>/)
    end
  end

  describe "Stats grid" do
    it "shows Health and Uptime stats" do
      get project_path(project)
      expect(response.body).to include("Instance Health")
      expect(response.body).to include("Uptime")
    end

    it "shows WebChat link instead of Port" do
      get project_path(project)
      expect(response.body).to include("WebChat")
      expect(response.body).not_to match(/stat-label.*Port/m)
    end

    it "shows webchat disabled by default with Turn On button" do
      get project_path(project)
      expect(response.body).to include("Disabled")
      expect(response.body).to include("Turn On")
    end

    it "shows 'Open Chat' when webchat is enabled" do
      project.update!(settings: (project.settings || {}).merge("webchat_enabled" => true))
      get project_path(project)
      expect(response.body).to include("Open Chat")
    end
  end

  describe "Instance Control" do
    it "shows restart and stop buttons" do
      get project_path(project)
      expect(response.body).to include("Restart")
      expect(response.body).to include("Stop")
    end

    it "shows logs link" do
      get project_path(project)
      expect(response.body).to include("Logs")
    end

    it "does NOT show reconfigure in Instance Control" do
      get project_path(project)
      # Reconfigure should be inside Settings, not in Instance Control
      body = response.body
      instance_control_section = body[/Instance Control.*?<\/div>\s*<\/div>/m]
      expect(instance_control_section).not_to include("Reconfigure") if instance_control_section
    end
  end

  describe "Settings section" do
    it "includes reconfigure option" do
      get project_path(project)
      expect(response.body).to include("Reconfigure Instance")
      expect(response.body).to include("Destroy and recreate")
    end

    it "shows API key and Telegram settings" do
      get project_path(project)
      expect(response.body).to include("AI Provider & Key")
      expect(response.body).to include("Telegram Bot Token")
    end

    it "label mentions reconfigure" do
      get project_path(project)
      expect(response.body).to include("API key, Telegram & Reconfigure")
    end
  end

  describe "Telegram Pairing link" do
    it "shows pairing management link" do
      get project_path(project)
      expect(response.body).to include("Telegram Pairing")
      expect(response.body).to include("Approve or revoke users")
    end
  end
end
