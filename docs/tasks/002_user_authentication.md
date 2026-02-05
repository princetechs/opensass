# Task 002: User Authentication (Devise)

## Objective
Set up Devise for user authentication with email/password login.

## Prerequisites
- Task 001 completed (all tests passing)

## Steps

### 1. Install Devise
```bash
bin/rails generate devise:install
```

### 2. Configure Devise
Update `config/initializers/devise.rb`:
```ruby
Devise.setup do |config|
  config.mailer_sender = 'noreply@opensass.example.com'
  config.case_insensitive_keys = [:email]
  config.strip_whitespace_keys = [:email]
  config.skip_session_storage = [:http_auth]
  config.stretches = Rails.env.test? ? 1 : 12
  config.reconfirmable = true
  config.expire_all_remember_me_on_sign_out = true
  config.password_length = 8..128
  config.email_regexp = /\A[^@\s]+@[^@\s]+\z/
  config.reset_password_within = 6.hours
  config.sign_out_via = :delete
  config.responder.error_status = :unprocessable_entity
  config.responder.redirect_status = :see_other
end
```

### 3. Generate User model
```bash
bin/rails generate devise User
```

### 4. Add custom fields to User migration
Modify the generated migration file:
```ruby
class DeviseCreateUsers < ActiveRecord::Migration[8.0]
  def change
    create_table :users do |t|
      ## Database authenticatable
      t.string :email,              null: false, default: ""
      t.string :encrypted_password, null: false, default: ""

      ## Recoverable
      t.string   :reset_password_token
      t.datetime :reset_password_sent_at

      ## Rememberable
      t.datetime :remember_created_at

      ## Trackable
      t.integer  :sign_in_count, default: 0, null: false
      t.datetime :current_sign_in_at
      t.datetime :last_sign_in_at
      t.string   :current_sign_in_ip
      t.string   :last_sign_in_ip

      ## Confirmable
      t.string   :confirmation_token
      t.datetime :confirmed_at
      t.datetime :confirmation_sent_at
      t.string   :unconfirmed_email

      ## Custom fields
      t.string :first_name
      t.string :last_name
      t.boolean :admin, default: false

      t.timestamps null: false
    end

    add_index :users, :email,                unique: true
    add_index :users, :reset_password_token, unique: true
    add_index :users, :confirmation_token,   unique: true
  end
end
```

### 5. Update User model
Update `app/models/user.rb`:
```ruby
class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :trackable, :confirmable

  # Validations
  validates :first_name, presence: true, length: { maximum: 50 }
  validates :last_name, presence: true, length: { maximum: 50 }
  validates :email, presence: true, format: { with: URI::MailTo::EMAIL_REGEXP }

  # Instance methods
  def full_name
    "#{first_name} #{last_name}".strip
  end

  def admin?
    admin == true
  end
end
```

### 6. Run migration
```bash
bin/rails db:migrate
```

### 7. Create User factory
Create `spec/factories/users.rb`:
```ruby
FactoryBot.define do
  factory :user do
    first_name { Faker::Name.first_name }
    last_name { Faker::Name.last_name }
    email { Faker::Internet.unique.email }
    password { 'password123' }
    password_confirmation { 'password123' }
    confirmed_at { Time.current }

    trait :unconfirmed do
      confirmed_at { nil }
    end

    trait :admin do
      admin { true }
    end
  end
end
```

### 8. Configure Devise test helpers
Create `spec/support/devise.rb`:
```ruby
RSpec.configure do |config|
  config.include Devise::Test::ControllerHelpers, type: :controller
  config.include Devise::Test::IntegrationHelpers, type: :request
  config.include Warden::Test::Helpers
end
```

---

## Test Cases

Create `spec/tasks/task_002_spec.rb`:

```ruby
require 'rails_helper'

RSpec.describe 'Task 002: User Authentication', type: :task do
  describe 'User model' do
    it 'exists' do
      expect(defined?(User)).to eq('constant')
    end

    it 'has Devise modules' do
      expect(User.devise_modules).to include(:database_authenticatable)
      expect(User.devise_modules).to include(:registerable)
      expect(User.devise_modules).to include(:recoverable)
      expect(User.devise_modules).to include(:rememberable)
      expect(User.devise_modules).to include(:validatable)
    end
  end

  describe 'User validations' do
    subject { build(:user) }

    it { should validate_presence_of(:first_name) }
    it { should validate_presence_of(:last_name) }
    it { should validate_presence_of(:email) }
    it { should validate_length_of(:first_name).is_at_most(50) }
    it { should validate_length_of(:last_name).is_at_most(50) }
  end

  describe 'User factory' do
    it 'creates a valid user' do
      user = build(:user)
      expect(user).to be_valid
    end

    it 'creates a confirmed user by default' do
      user = create(:user)
      expect(user.confirmed?).to be true
    end

    it 'can create an unconfirmed user' do
      user = create(:user, :unconfirmed)
      expect(user.confirmed?).to be false
    end

    it 'can create an admin user' do
      user = create(:user, :admin)
      expect(user.admin?).to be true
    end
  end

  describe 'User instance methods' do
    let(:user) { build(:user, first_name: 'John', last_name: 'Doe') }

    it 'returns full_name' do
      expect(user.full_name).to eq('John Doe')
    end

    it 'returns admin? correctly for non-admin' do
      expect(user.admin?).to be false
    end

    it 'returns admin? correctly for admin' do
      user.admin = true
      expect(user.admin?).to be true
    end
  end

  describe 'User authentication' do
    let!(:user) { create(:user, email: 'test@example.com', password: 'password123') }

    it 'authenticates with correct password' do
      authenticated = User.find_by(email: 'test@example.com')&.valid_password?('password123')
      expect(authenticated).to be true
    end

    it 'rejects incorrect password' do
      authenticated = User.find_by(email: 'test@example.com')&.valid_password?('wrongpassword')
      expect(authenticated).to be false
    end

    it 'finds user by email case-insensitively' do
      found = User.find_by(email: 'TEST@EXAMPLE.COM')
      expect(found).to be_nil # Devise finds with exact match, but validates case-insensitively
    end
  end

  describe 'User database columns' do
    it 'has email column' do
      expect(User.column_names).to include('email')
    end

    it 'has encrypted_password column' do
      expect(User.column_names).to include('encrypted_password')
    end

    it 'has first_name column' do
      expect(User.column_names).to include('first_name')
    end

    it 'has last_name column' do
      expect(User.column_names).to include('last_name')
    end

    it 'has admin column' do
      expect(User.column_names).to include('admin')
    end

    it 'has confirmed_at column' do
      expect(User.column_names).to include('confirmed_at')
    end
  end
end
```

Also create `spec/models/user_spec.rb`:

```ruby
require 'rails_helper'

RSpec.describe User, type: :model do
  describe 'validations' do
    subject { build(:user) }

    it { should validate_presence_of(:first_name) }
    it { should validate_presence_of(:last_name) }
    it { should validate_presence_of(:email) }
    it { should validate_length_of(:first_name).is_at_most(50) }
    it { should validate_length_of(:last_name).is_at_most(50) }
  end

  describe '#full_name' do
    it 'combines first and last name' do
      user = build(:user, first_name: 'Jane', last_name: 'Smith')
      expect(user.full_name).to eq('Jane Smith')
    end

    it 'handles whitespace' do
      user = build(:user, first_name: '  John  ', last_name: '  Doe  ')
      expect(user.full_name).to include('John')
    end
  end

  describe '#admin?' do
    it 'returns true for admin users' do
      user = build(:user, admin: true)
      expect(user.admin?).to be true
    end

    it 'returns false for non-admin users' do
      user = build(:user, admin: false)
      expect(user.admin?).to be false
    end
  end

  describe 'email uniqueness' do
    before { create(:user, email: 'unique@example.com') }

    it 'validates uniqueness of email' do
      duplicate = build(:user, email: 'unique@example.com')
      expect(duplicate).not_to be_valid
    end
  end
end
```

---

## Success Criteria

Run the tests:
```bash
bundle exec rspec spec/tasks/task_002_spec.rb spec/models/user_spec.rb
```

✅ **Task is complete when all tests pass (green)**

## Files Created/Modified
- `config/initializers/devise.rb` (modified)
- `app/models/user.rb` (new/modified)
- `db/migrate/xxx_devise_create_users.rb` (new)
- `spec/factories/users.rb` (new)
- `spec/support/devise.rb` (new)
- `spec/tasks/task_002_spec.rb` (new)
- `spec/models/user_spec.rb` (new)
