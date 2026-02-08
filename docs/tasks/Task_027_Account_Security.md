# Task 027: Account Security Enhancements

## Objective
Enhance authentication security with account locking and session timeouts.

## Prerequisites
- Devise configured (Task 002)

## Current State
- Devise is installed but `:lockable` and `:timeoutable` are not enabled.

---

## Steps

### Step 1: Generate Migration for Lockable

```bash
rails generate migration AddLockableToUsers \
  failed_attempts:integer \
  unlock_token:string \
  locked_at:datetime
```

```ruby
class AddLockableToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :failed_attempts, :integer, default: 0, null: false
    add_column :users, :unlock_token, :string
    add_column :users, :locked_at, :datetime
    add_index :users, :unlock_token, unique: true
  end
end
```

### Step 2: Update User Model

```ruby
class User < ApplicationRecord
  devise :database_authenticatable, :registerable,
         :recoverable, :rememberable, :validatable,
         :confirmable, :lockable, :timeoutable, :trackable
end
```

### Step 3: Configure Devise Initializer

```ruby
# config/initializers/devise.rb

# Lockable configuration
config.lock_strategy = :failed_attempts
config.unlock_keys = [:email]
config.unlock_strategy = :both  # :email, :time, or :both
config.maximum_attempts = 5
config.unlock_in = 1.hour
config.last_attempt_warning = true

# Timeoutable configuration
config.timeout_in = 30.minutes
```

### Step 4: Update Flash Messages (Optional)

```yaml
# config/locales/devise.en.yml
en:
  devise:
    failure:
      locked: "Your account is locked due to too many failed attempts. Try again in %{count}."
      last_attempt: "You have one more attempt before your account is locked."
```

---

## Test Cases

```ruby
RSpec.describe "Account Security" do
  describe "lockable" do
    it "locks account after 5 failed attempts" do
      user = create(:user)
      5.times do
        post '/users/sign_in', params: { user: { email: user.email, password: 'wrong' } }
      end
      user.reload
      expect(user.access_locked?).to be true
    end
  end

  describe "timeoutable" do
    it "times out session after inactivity" do
      # Configure timeoutable in test
    end
  end
end
```

---

## Success Criteria

- [ ] Migration adds `failed_attempts`, `unlock_token`, `locked_at` to users
- [ ] User model includes `:lockable` and `:timeoutable`
- [ ] Accounts lock after 5 failed attempts
- [ ] Accounts auto-unlock after 1 hour
- [ ] Sessions timeout after 30 minutes of inactivity
