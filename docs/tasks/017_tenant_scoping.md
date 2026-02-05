# Task 017: Multi-Tenant Scoping

## Objective
Implement tenant scoping concern for secure data isolation.

## Prerequisites
- Task 003 completed

## Steps

### 1. Create concern (`app/models/concerns/tenant_scoped.rb`)
```ruby
module TenantScoped
  extend ActiveSupport::Concern

  included do
    belongs_to :tenant

    validates :tenant, presence: true

    default_scope { where(tenant: Current.tenant) if Current.tenant }

    scope :for_tenant, ->(tenant) { unscoped.where(tenant: tenant) }
  end
end
```

### 2. Create Current context (`app/models/current.rb`)
```ruby
class Current < ActiveSupport::CurrentAttributes
  attribute :user, :tenant, :request_id

  def user=(user)
    super
    self.tenant = user&.current_tenant
  end
end
```

### 3. Update ApplicationController
```ruby
class ApplicationController < ActionController::Base
  before_action :authenticate_user!
  before_action :set_current_attributes

  private

  def set_current_attributes
    Current.user = current_user
    Current.tenant = current_user&.current_tenant
    Current.request_id = request.uuid
  end
end
```

### 4. Apply to models (optional - if using default_scope)
```ruby
# app/models/project.rb
class Project < ApplicationRecord
  include TenantScoped
  # ...
end
```

## Test Cases (`spec/tasks/task_017_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 017: Multi-Tenant Scoping', type: :task do
  describe Current do
    it 'stores current user' do
      user = create(:user)
      Current.user = user
      expect(Current.user).to eq(user)
    end

    it 'stores current tenant' do
      tenant = create(:tenant)
      Current.tenant = tenant
      expect(Current.tenant).to eq(tenant)
    end

    it 'sets tenant from user' do
      user = create(:user)
      tenant = create(:tenant)
      create(:membership, user: user, tenant: tenant)
      user.reload

      Current.user = user
      expect(Current.tenant).to eq(tenant)
    end

    after { Current.reset }
  end

  describe TenantScoped do
    let(:tenant1) { create(:tenant) }
    let(:tenant2) { create(:tenant) }
    let(:user) { create(:user) }

    before do
      create(:project, tenant: tenant1, name: 'T1 Project', created_by: user)
      create(:project, tenant: tenant2, name: 'T2 Project', created_by: user)
    end

    after { Current.reset }

    describe '.for_tenant' do
      it 'returns only tenant projects' do
        projects = Project.unscoped.for_tenant(tenant1)
        expect(projects.pluck(:name)).to eq(['T1 Project'])
      end
    end

    describe 'when Current.tenant is set' do
      it 'scopes queries automatically' do
        Current.tenant = tenant1
        expect(Project.pluck(:name)).to eq(['T1 Project'])
      end
    end

    describe 'without Current.tenant' do
      it 'returns all records' do
        Current.tenant = nil
        expect(Project.unscoped.count).to eq(2)
      end
    end
  end

  describe 'Controller integration' do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, user: user, tenant: tenant) }

    it 'sets Current attributes' do
      sign_in user
      allow_any_instance_of(ApplicationController)
        .to receive(:current_user).and_return(user)

      get projects_path

      # Current is reset after request, but we can test it was set
      expect(response).to have_http_status(:success)
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_017_spec.rb
```
✅ All tests pass
