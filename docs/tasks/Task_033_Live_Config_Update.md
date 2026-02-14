# Task 033: Live Config Update (API Key & Telegram Bot Token)

## Objective
Allow users to update their API key and Telegram bot token on a running container without destroying it. Changes are applied via config file update + container restart (preserves data).

## Prerequisites
- Task 032 (Cancel Subscription)
- Running container infrastructure
- ConfigBuilder service

## Steps

### 1. Add "Settings" section to project show page
Below the Instance Control card, add a collapsible "Settings" section with:
- API Key: provider selector + key input (pre-filled with masked current key)
- Telegram Bot Token: input field (pre-filled with masked current token)
- "Save & Apply" button

### 2. Route
```ruby
# In projects resource
member do
  patch :update_settings
end
```

### 3. ProjectsController#update_settings
- Accepts api_key_provider, api_key_value, telegram_bot_token params
- Updates UserApiKey record if API key changed
- Updates project.settings["telegram_bot_token"] if token changed
- Regenerates config via ConfigBuilder
- Writes new config to container (local: docker exec, remote: SSH)
- Writes new auth-profiles.json if needed
- Restarts container (docker restart, not destroy)
- Redirects with success notice

### 4. Service: Containers::ConfigUpdater
New service that:
- Takes a project + new config JSON + optional auth_profiles JSON
- Writes config to the running container
- Restarts the container
- Works for both local and remote containers

### 5. UI form
- Show current provider and masked key (last 8 chars)
- Show current Telegram token masked
- Provider dropdown matching project creation form
- "Save & Apply" button with notice: "Container will restart (~10s downtime)"

## Test Cases

```ruby
# spec/tasks/task_033_spec.rb
require 'rails_helper'

RSpec.describe "Task 033: Live Config Update", type: :request do
  let(:user) { create(:user, :active_subscriber) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
  let(:project) { create(:project, tenant: tenant, status: "running", created_by: user, 
                          settings: { "telegram_bot_token" => "old_token" }) }

  before do
    sign_in user
    user.user_api_keys.create!(provider: "anthropic_subscription", api_key: "sk-ant-old-key")
  end

  describe "PATCH /projects/:id/update_settings" do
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

    it "shows success notice" do
      patch update_settings_project_path(project), params: { telegram_bot_token: "new_token" }
      expect(flash[:notice]).to include("updated")
    end

    it "rejects empty submissions" do
      patch update_settings_project_path(project), params: {}
      expect(response).to redirect_to(project_path(project))
      expect(flash[:alert]).to be_present
    end
  end

  describe "Project show page" do
    it "shows settings section" do
      get project_path(project)
      expect(response.body).to include("Settings")
      expect(response.body).to include("API Key")
      expect(response.body).to include("Telegram Bot Token")
    end
  end
end
```

## Success Criteria
- [ ] Settings form on project show page
- [ ] API key update works without destroying container
- [ ] Telegram bot token update works without destroying container
- [ ] Container restarts (not destroys) on config change
- [ ] Works for both local and remote containers
- [ ] All test cases pass: `bundle exec rspec spec/tasks/task_033_spec.rb`
