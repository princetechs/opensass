# Task 004: Project & Container Models

## Objective
Create Project and Container models for managing OpenClaw instances.

## Prerequisites
- Task 003 completed

## Steps

### 1. Generate models
```bash
bin/rails g model Project tenant:references created_by:references name:string description:text status:string gateway_token:string settings:jsonb
bin/rails g model Container project:references docker_id:string docker_name:string image:string host_port:integer status:string health_status:string started_at:datetime stopped_at:datetime resource_usage:jsonb
bin/rails db:migrate
```

### 2. Create Project model (`app/models/project.rb`)
```ruby
class Project < ApplicationRecord
  include AASM

  belongs_to :tenant
  belongs_to :created_by, class_name: 'User'
  has_one :container, dependent: :destroy
  has_many :llm_configs, dependent: :destroy

  validates :name, presence: true, length: { minimum: 2, maximum: 100 },
                   uniqueness: { scope: :tenant_id }

  encrypts :gateway_token
  before_create :generate_gateway_token

  aasm column: :status do
    state :pending, initial: true
    state :provisioning, :running, :stopped, :error

    event :provision do
      transitions from: :pending, to: :provisioning
    end
    event :start do
      transitions from: [:provisioning, :stopped], to: :running
    end
    event :stop do
      transitions from: :running, to: :stopped
    end
    event :fail do
      transitions from: [:pending, :provisioning, :running], to: :error
    end
  end

  def webchat_url
    return nil unless container&.running?
    "http://#{OpenSass.config.app_domain}:#{container.host_port}"
  end

  private

  def generate_gateway_token
    self.gateway_token ||= SecureRandom.hex(32)
  end
end
```

### 3. Create Container model (`app/models/container.rb`)
```ruby
class Container < ApplicationRecord
  include AASM

  belongs_to :project

  validates :image, presence: true
  validates :docker_id, uniqueness: true, allow_nil: true
  validates :host_port, uniqueness: true, allow_nil: true

  aasm column: :status do
    state :created, initial: true
    state :running, :stopped, :error, :removed

    event :start do
      transitions from: [:created, :stopped], to: :running
      after { update!(started_at: Time.current) }
    end
    event :stop do
      transitions from: :running, to: :stopped
      after { update!(stopped_at: Time.current) }
    end
  end

  def running?
    status == 'running'
  end

  def uptime_formatted
    return 'N/A' unless running? && started_at
    ActiveSupport::Duration.build(Time.current - started_at).inspect
  end
end
```

### 4. Factories (`spec/factories/`)
```ruby
# projects.rb
FactoryBot.define do
  factory :project do
    tenant
    created_by { association :user }
    name { Faker::App.unique.name }
    trait :running do
      status { 'running' }
      after(:create) { |p| create(:container, :running, project: p) }
    end
  end
end

# containers.rb
FactoryBot.define do
  factory :container do
    project
    docker_id { SecureRandom.hex(32) }
    image { 'ghcr.io/openclaw/openclaw:latest' }
    host_port { rand(19000..20000) }
    trait :running do
      status { 'running' }
      started_at { 1.hour.ago }
    end
  end
end
```

## Test Cases (`spec/tasks/task_004_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 004: Project & Container', type: :task do
  describe Project do
    it { expect(build(:project)).to be_valid }
    it { should belong_to(:tenant) }
    it { should have_one(:container) }
    it { should validate_presence_of(:name) }

    it 'generates gateway token' do
      project = create(:project)
      expect(project.gateway_token).to be_present
    end

    it 'has AASM states' do
      project = create(:project)
      expect(project.pending?).to be true
      project.provision!
      expect(project.provisioning?).to be true
    end
  end

  describe Container do
    it { expect(build(:container)).to be_valid }
    it { should belong_to(:project) }
    it { should validate_presence_of(:image) }

    it 'has AASM states' do
      container = create(:container)
      container.start!
      expect(container.running?).to be true
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_004_spec.rb
```
✅ All tests pass
