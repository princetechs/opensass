# Task 003: Tenant & Membership Models

## Objective
Create the multi-tenancy foundation with Tenant and Membership models.

## Prerequisites
- Task 001 completed
- Task 002 completed (User model exists)

## Steps

### 1. Generate Tenant model
```bash
bin/rails generate model Tenant name:string subdomain:string plan:string settings:jsonb active:boolean trial_ends_at:datetime
```

### 2. Update Tenant migration
```ruby
class CreateTenants < ActiveRecord::Migration[8.0]
  def change
    create_table :tenants do |t|
      t.string :name, null: false
      t.string :subdomain, null: false
      t.string :plan, default: 'free'
      t.jsonb :settings, default: {}
      t.boolean :active, default: true
      t.datetime :trial_ends_at

      t.timestamps
    end

    add_index :tenants, :subdomain, unique: true
    add_index :tenants, :active
  end
end
```

### 3. Generate Membership model
```bash
bin/rails generate model Membership user:references tenant:references role:string accepted_at:datetime
```

### 4. Update Membership migration
```ruby
class CreateMemberships < ActiveRecord::Migration[8.0]
  def change
    create_table :memberships do |t|
      t.references :user, null: false, foreign_key: true
      t.references :tenant, null: false, foreign_key: true
      t.string :role, default: 'member'
      t.datetime :accepted_at

      t.timestamps
    end

    add_index :memberships, [:user_id, :tenant_id], unique: true
    add_index :memberships, :role
  end
end
```

### 5. Run migrations
```bash
bin/rails db:migrate
```

### 6. Create Tenant model
Update `app/models/tenant.rb`:
```ruby
class Tenant < ApplicationRecord
  # Associations
  has_many :memberships, dependent: :destroy
  has_many :users, through: :memberships
  has_many :projects, dependent: :destroy

  # Validations
  validates :name, presence: true, length: { minimum: 2, maximum: 100 }
  validates :subdomain, presence: true,
                        uniqueness: { case_sensitive: false },
                        length: { minimum: 3, maximum: 63 },
                        format: {
                          with: /\A[a-z][a-z0-9-]*[a-z0-9]\z/,
                          message: 'must start with a letter, contain only lowercase letters, numbers, and hyphens'
                        }
  validates :plan, inclusion: { in: %w[free starter pro enterprise] }

  # Scopes
  scope :active, -> { where(active: true) }

  # Callbacks
  before_validation :normalize_subdomain

  # Class methods
  def self.plans
    %w[free starter pro enterprise]
  end

  # Instance methods
  def owner
    memberships.find_by(role: 'owner')&.user
  end

  def admins
    users.joins(:memberships).where(memberships: { role: %w[owner admin] })
  end

  def trial_active?
    trial_ends_at.present? && trial_ends_at > Time.current
  end

  def trial_expired?
    trial_ends_at.present? && trial_ends_at <= Time.current
  end

  private

  def normalize_subdomain
    self.subdomain = subdomain.to_s.downcase.strip if subdomain.present?
  end
end
```

### 7. Create Membership model
Update `app/models/membership.rb`:
```ruby
class Membership < ApplicationRecord
  # Associations
  belongs_to :user
  belongs_to :tenant

  # Validations
  validates :role, presence: true, inclusion: { in: %w[owner admin member] }
  validates :user_id, uniqueness: { scope: :tenant_id, message: 'is already a member of this tenant' }

  # Scopes
  scope :accepted, -> { where.not(accepted_at: nil) }
  scope :pending, -> { where(accepted_at: nil) }
  scope :owners, -> { where(role: 'owner') }
  scope :admins, -> { where(role: %w[owner admin]) }

  # Class methods
  def self.roles
    %w[owner admin member]
  end

  # Instance methods
  def accepted?
    accepted_at.present?
  end

  def pending?
    accepted_at.nil?
  end

  def owner?
    role == 'owner'
  end

  def admin?
    role.in?(%w[owner admin])
  end

  def accept!
    update!(accepted_at: Time.current)
  end
end
```

### 8. Update User model with tenant associations
Add to `app/models/user.rb`:
```ruby
class User < ApplicationRecord
  # ... existing devise code ...

  # Associations
  has_many :memberships, dependent: :destroy
  has_many :tenants, through: :memberships
  has_many :owned_tenants, -> { joins(:memberships).where(memberships: { role: 'owner' }) },
           through: :memberships,
           source: :tenant

  # Instance methods (add these)
  def current_tenant
    @current_tenant ||= tenants.first
  end

  def current_tenant=(tenant)
    @current_tenant = tenant
  end

  def member_of?(tenant)
    memberships.exists?(tenant: tenant)
  end

  def role_in(tenant)
    memberships.find_by(tenant: tenant)&.role
  end

  def admin_of?(tenant)
    role_in(tenant).in?(%w[owner admin])
  end

  def owner_of?(tenant)
    role_in(tenant) == 'owner'
  end
end
```

### 9. Create factories
Create `spec/factories/tenants.rb`:
```ruby
FactoryBot.define do
  factory :tenant do
    name { Faker::Company.name }
    subdomain { Faker::Internet.unique.slug(glue: '-') }
    plan { 'free' }
    active { true }

    trait :with_trial do
      trial_ends_at { 14.days.from_now }
    end

    trait :expired_trial do
      trial_ends_at { 1.day.ago }
    end

    trait :pro do
      plan { 'pro' }
    end

    trait :inactive do
      active { false }
    end
  end
end
```

Create `spec/factories/memberships.rb`:
```ruby
FactoryBot.define do
  factory :membership do
    user
    tenant
    role { 'member' }
    accepted_at { Time.current }

    trait :owner do
      role { 'owner' }
    end

    trait :admin do
      role { 'admin' }
    end

    trait :pending do
      accepted_at { nil }
    end
  end
end
```

---

## Test Cases

Create `spec/tasks/task_003_spec.rb`:

```ruby
require 'rails_helper'

RSpec.describe 'Task 003: Tenant & Membership Models', type: :task do
  describe 'Tenant model' do
    it 'exists' do
      expect(defined?(Tenant)).to eq('constant')
    end

    describe 'validations' do
      subject { build(:tenant) }

      it { should validate_presence_of(:name) }
      it { should validate_presence_of(:subdomain) }
      it { should validate_uniqueness_of(:subdomain).case_insensitive }
      it { should validate_length_of(:name).is_at_least(2).is_at_most(100) }
      it { should validate_length_of(:subdomain).is_at_least(3).is_at_most(63) }
    end

    describe 'associations' do
      it { should have_many(:memberships).dependent(:destroy) }
      it { should have_many(:users).through(:memberships) }
    end

    describe 'subdomain format validation' do
      it 'accepts valid subdomain' do
        tenant = build(:tenant, subdomain: 'my-company')
        expect(tenant).to be_valid
      end

      it 'rejects subdomain starting with number' do
        tenant = build(:tenant, subdomain: '123company')
        expect(tenant).not_to be_valid
      end

      it 'rejects subdomain with uppercase' do
        tenant = build(:tenant, subdomain: 'MyCompany')
        expect(tenant).not_to be_valid
      end

      it 'rejects subdomain with special characters' do
        tenant = build(:tenant, subdomain: 'my_company')
        expect(tenant).not_to be_valid
      end
    end

    describe '#trial_active?' do
      it 'returns true when trial not expired' do
        tenant = build(:tenant, trial_ends_at: 1.day.from_now)
        expect(tenant.trial_active?).to be true
      end

      it 'returns false when trial expired' do
        tenant = build(:tenant, trial_ends_at: 1.day.ago)
        expect(tenant.trial_active?).to be false
      end
    end
  end

  describe 'Membership model' do
    it 'exists' do
      expect(defined?(Membership)).to eq('constant')
    end

    describe 'validations' do
      subject { build(:membership) }

      it { should validate_presence_of(:role) }
      it { should validate_inclusion_of(:role).in_array(%w[owner admin member]) }
    end

    describe 'associations' do
      it { should belong_to(:user) }
      it { should belong_to(:tenant) }
    end

    describe 'role methods' do
      it '#owner? returns true for owner' do
        membership = build(:membership, :owner)
        expect(membership.owner?).to be true
      end

      it '#admin? returns true for admin' do
        membership = build(:membership, :admin)
        expect(membership.admin?).to be true
      end

      it '#admin? returns true for owner' do
        membership = build(:membership, :owner)
        expect(membership.admin?).to be true
      end
    end

    describe '#accept!' do
      it 'sets accepted_at timestamp' do
        membership = create(:membership, :pending)
        expect(membership.pending?).to be true

        membership.accept!
        expect(membership.accepted?).to be true
      end
    end
  end

  describe 'User tenant associations' do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }

    it 'can belong to multiple tenants' do
      tenant2 = create(:tenant)
      create(:membership, user: user, tenant: tenant)
      create(:membership, user: user, tenant: tenant2)

      expect(user.tenants.count).to eq(2)
    end

    it '#member_of? returns true when user is member' do
      create(:membership, user: user, tenant: tenant)
      expect(user.member_of?(tenant)).to be true
    end

    it '#member_of? returns false when user is not member' do
      expect(user.member_of?(tenant)).to be false
    end

    it '#role_in returns the correct role' do
      create(:membership, user: user, tenant: tenant, role: 'admin')
      expect(user.role_in(tenant)).to eq('admin')
    end

    it '#admin_of? returns true for admin' do
      create(:membership, user: user, tenant: tenant, role: 'admin')
      expect(user.admin_of?(tenant)).to be true
    end

    it '#owner_of? returns true for owner' do
      create(:membership, user: user, tenant: tenant, role: 'owner')
      expect(user.owner_of?(tenant)).to be true
    end
  end
end
```

Create `spec/models/tenant_spec.rb`:
```ruby
require 'rails_helper'

RSpec.describe Tenant, type: :model do
  describe 'validations' do
    subject { build(:tenant) }

    it { should validate_presence_of(:name) }
    it { should validate_presence_of(:subdomain) }
    it { should validate_uniqueness_of(:subdomain).case_insensitive }
  end

  describe 'associations' do
    it { should have_many(:memberships).dependent(:destroy) }
    it { should have_many(:users).through(:memberships) }
  end

  describe '.plans' do
    it 'returns available plans' do
      expect(Tenant.plans).to eq(%w[free starter pro enterprise])
    end
  end

  describe '#owner' do
    it 'returns the owner user' do
      tenant = create(:tenant)
      owner = create(:user)
      create(:membership, :owner, user: owner, tenant: tenant)

      expect(tenant.owner).to eq(owner)
    end
  end
end
```

Create `spec/models/membership_spec.rb`:
```ruby
require 'rails_helper'

RSpec.describe Membership, type: :model do
  describe 'validations' do
    subject { build(:membership) }

    it { should validate_presence_of(:role) }
    it { should validate_inclusion_of(:role).in_array(%w[owner admin member]) }
  end

  describe 'associations' do
    it { should belong_to(:user) }
    it { should belong_to(:tenant) }
  end

  describe 'uniqueness' do
    it 'prevents duplicate memberships' do
      user = create(:user)
      tenant = create(:tenant)
      create(:membership, user: user, tenant: tenant)

      duplicate = build(:membership, user: user, tenant: tenant)
      expect(duplicate).not_to be_valid
    end
  end
end
```

---

## Success Criteria

Run the tests:
```bash
bundle exec rspec spec/tasks/task_003_spec.rb spec/models/tenant_spec.rb spec/models/membership_spec.rb
```

✅ **Task is complete when all tests pass (green)**

## Files Created/Modified
- `app/models/tenant.rb` (new)
- `app/models/membership.rb` (new)
- `app/models/user.rb` (modified - added associations)
- `db/migrate/xxx_create_tenants.rb` (new)
- `db/migrate/xxx_create_memberships.rb` (new)
- `spec/factories/tenants.rb` (new)
- `spec/factories/memberships.rb` (new)
- `spec/tasks/task_003_spec.rb` (new)
- `spec/models/tenant_spec.rb` (new)
- `spec/models/membership_spec.rb` (new)
