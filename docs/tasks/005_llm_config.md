# Task 005: LLM Configuration Model

## Objective
Create LlmConfig model for storing LLM provider API keys.

## Prerequisites
- Task 004 completed

## Steps

### 1. Generate model
```bash
bin/rails g model LlmConfig project:references provider:string api_key:string model_name:string is_primary:boolean enabled:boolean settings:jsonb
bin/rails db:migrate
```

### 2. Create model (`app/models/llm_config.rb`)
```ruby
class LlmConfig < ApplicationRecord
  PROVIDERS = %w[openai anthropic openrouter google ollama].freeze

  belongs_to :project

  validates :provider, presence: true, inclusion: { in: PROVIDERS }
  validates :provider, uniqueness: { scope: :project_id }
  validates :api_key, presence: true

  encrypts :api_key

  scope :enabled, -> { where(enabled: true) }
  scope :primary, -> { where(is_primary: true) }

  def self.providers
    PROVIDERS
  end

  def provider_name
    provider.titleize
  end
end
```

### 3. Factory (`spec/factories/llm_configs.rb`)
```ruby
FactoryBot.define do
  factory :llm_config do
    project
    provider { 'openai' }
    api_key { "sk-#{SecureRandom.hex(24)}" }
    model_name { 'gpt-4o' }
    is_primary { true }
    enabled { true }

    trait :anthropic do
      provider { 'anthropic' }
      api_key { "sk-ant-#{SecureRandom.hex(24)}" }
      model_name { 'claude-3-5-sonnet' }
    end

    trait :disabled do
      enabled { false }
    end
  end
end
```

## Test Cases (`spec/tasks/task_005_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 005: LLM Config', type: :task do
  describe LlmConfig do
    it { expect(build(:llm_config)).to be_valid }
    it { should belong_to(:project) }
    it { should validate_presence_of(:provider) }
    it { should validate_presence_of(:api_key) }

    it 'encrypts api_key' do
      config = create(:llm_config, api_key: 'secret-key')
      expect(config.api_key).to eq('secret-key')
      expect(config.api_key_before_type_cast).not_to eq('secret-key')
    end

    it 'validates provider uniqueness per project' do
      project = create(:project)
      create(:llm_config, project: project, provider: 'openai')
      duplicate = build(:llm_config, project: project, provider: 'openai')
      expect(duplicate).not_to be_valid
    end

    it 'has providers list' do
      expect(LlmConfig.providers).to include('openai', 'anthropic')
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_005_spec.rb
```
✅ All tests pass
