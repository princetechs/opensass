# Task 023: User-Level API Keys

## Objective
Enable users to store their own LLM API keys at the user level, which take precedence over project-level keys.

## Prerequisites
- Task 005 (LLM Configuration Model) - Complete
- Task 008 (Container Provisioner Service) - Complete

## Current Architecture
```
User → Tenant → Project → LlmConfig (project-level keys)
```

## Proposed Architecture
```
User → UserApiKey (user-level keys, takes precedence)
     → Tenant → Project → LlmConfig (project-level fallback)
```

## API Key Resolution Priority
1. **User-Level Key** - If user has a key for the provider, use it
2. **Project-Level Key** - Fall back to project's LlmConfig
3. **No Key** - Provider not configured

---

## Steps

### Step 1: Create UserApiKey Model

```bash
rails generate model UserApiKey \
  user:references \
  provider:string \
  api_key:string \
  enabled:boolean \
  name:string
```

**Model Definition:**
```ruby
class UserApiKey < ApplicationRecord
  PROVIDERS = %w[openai anthropic google azure bedrock].freeze
  
  belongs_to :user
  
  encrypts :api_key
  
  validates :provider, presence: true, inclusion: { in: PROVIDERS }
  validates :provider, uniqueness: { scope: :user_id }
  validates :api_key, presence: true
  
  scope :enabled, -> { where(enabled: true) }
  scope :for_provider, ->(provider) { find_by(provider: provider, enabled: true) }
end
```

### Step 2: Update User Model

```ruby
class User < ApplicationRecord
  has_many :user_api_keys, dependent: :destroy
  
  def api_key_for(provider)
    user_api_keys.enabled.find_by(provider: provider)&.api_key
  end
end
```

### Step 3: Create ApiKeyResolver Service

```ruby
module Containers
  class ApiKeyResolver < BaseService
    def initialize(user:, project:)
      @user = user
      @project = project
    end
    
    def resolve(provider)
      # Priority 1: User-level key
      user_key = @user&.user_api_keys&.enabled&.find_by(provider: provider)
      return user_key.api_key if user_key&.api_key.present?
      
      # Priority 2: Project-level key
      project_config = @project.llm_configs.enabled.find_by(provider: provider)
      return project_config.api_key if project_config&.has_api_key?
      
      # No key found
      nil
    end
    
    def all_keys
      keys = {}
      LlmConfig::PROVIDERS.each do |provider|
        key = resolve(provider)
        keys[provider] = key if key.present?
      end
      keys
    end
  end
end
```

### Step 4: Update Provisioner

Modify `build_api_keys_for_config` to use the new resolver:

```ruby
def build_api_keys_for_config
  resolver = ApiKeyResolver.new(user: @user, project: @project)
  
  api_keys = {}
  LlmConfig::PROVIDERS.each do |provider|
    key = resolver.resolve(provider)
    next unless key
    
    env_var_name = API_KEY_ENV_MAPPING[provider]
    api_keys[env_var_name] = key if env_var_name
  end
  
  api_keys
end
```

### Step 5: Create User Settings Controller

```ruby
class UserApiKeysController < ApplicationController
  def index
    @api_keys = current_user.user_api_keys
  end
  
  def new
    @api_key = current_user.user_api_keys.new
  end
  
  def create
    @api_key = current_user.user_api_keys.new(api_key_params)
    if @api_key.save
      redirect_to user_api_keys_path, notice: "API key added successfully"
    else
      render :new
    end
  end
  
  def destroy
    @api_key = current_user.user_api_keys.find(params[:id])
    @api_key.destroy
    redirect_to user_api_keys_path, notice: "API key removed"
  end
  
  private
  
  def api_key_params
    params.require(:user_api_key).permit(:provider, :api_key, :name, :enabled)
  end
end
```

### Step 6: Add Routes

```ruby
resources :user_api_keys, path: 'settings/api-keys', only: [:index, :new, :create, :destroy]
```

### Step 7: Create Views

- `app/views/user_api_keys/index.html.erb` - List user's API keys
- `app/views/user_api_keys/new.html.erb` - Add new API key form

---

## Test Cases

```ruby
# spec/tasks/task_023_spec.rb
RSpec.describe "Task 023: User-Level API Keys" do
  describe "UserApiKey model" do
    it "encrypts api_key" do
      key = create(:user_api_key, api_key: "sk-test-123")
      expect(key.api_key).to eq("sk-test-123")
    end
    
    it "validates unique provider per user" do
      user = create(:user)
      create(:user_api_key, user: user, provider: "openai")
      duplicate = build(:user_api_key, user: user, provider: "openai")
      expect(duplicate).not_to be_valid
    end
  end
  
  describe "ApiKeyResolver" do
    it "returns user key when both exist" do
      user = create(:user)
      user_key = create(:user_api_key, user: user, provider: "openai", api_key: "user-key")
      project = create(:project)
      create(:llm_config, project: project, provider: "openai", api_key: "project-key")
      
      resolver = Containers::ApiKeyResolver.new(user: user, project: project)
      expect(resolver.resolve("openai")).to eq("user-key")
    end
    
    it "falls back to project key when no user key" do
      user = create(:user)
      project = create(:project)
      create(:llm_config, project: project, provider: "openai", api_key: "project-key")
      
      resolver = Containers::ApiKeyResolver.new(user: user, project: project)
      expect(resolver.resolve("openai")).to eq("project-key")
    end
  end
end
```

---

## Success Criteria

- [ ] UserApiKey model exists with encryption
- [ ] User can add/remove API keys via settings page
- [ ] ApiKeyResolver correctly prioritizes user keys over project keys
- [ ] Provisioner uses resolved keys when creating containers
- [ ] All tests pass
