# Task 031: Signup Verification & Payment-Gated Access

## Objective
Implement email verification for new signups and integrate payment-gated access to prevent resource misuse while offering a 1-day (24-hour) free trial.

## Prerequisites
- Task 002 completed (Devise authentication is configured with `:confirmable`)
- DodoPayments account and API credentials
- Email delivery configured (e.g., SendGrid, Mailgun, or SMTP)

## Current State
- Devise is installed with `:confirmable` module enabled
- Users can currently sign up and login
- No payment gateway integration exists
- No trial period mechanism exists

---

## Strategy Recommendations

### Approach 1: Email Verification + Payment-Gated Access (Recommended)
This hybrid approach provides the best balance of security and user experience:

**Flow:**
1. User signs up → Email verification sent
2. User confirms email → Account status: `verified_unsubscribed`
3. User completes payment → 24-hour free trial starts OR subscription activates
4. User can access resources during trial or active subscription
5. Trial expires → User must subscribe to continue

**Pros:**
- Prevents spam/bot signups via email verification
- Prevents resource abuse via payment requirement
- 1-hour trial allows legitimate users to test the service
- Clear conversion funnel: signup → verify → try → subscribe
- Can track trial usage and conversion rates

**Cons:**
- Higher friction for users (both email AND payment)
- May reduce signup conversion rate

### Approach 2: Email Verification Only with Usage Limits
Free tier with strict rate limits and resource quotas:

**Flow:**
1. User signs up → Email verification sent
2. User confirms email → Gets limited free tier access
3. Usage limits enforced (API calls, containers, etc.)
4. User must upgrade to paid plan for more resources

**Pros:**
- Lower friction - no payment required upfront
- Can implement resource quotas, rate limiting, IP tracking
- Better for freemium model

**Cons:**
- Sophisticated users can still abuse with multiple emails
- Requires robust rate limiting infrastructure
- More complex quota management

### Approach 3: Payment-First Model (No Free Trial)
Require payment upfront before any access:

**Pros:**
- Strongest protection against abuse
- Immediate revenue generation
- Simplest to implement

**Cons:**
- Very high friction - will significantly reduce conversions
- Users can't try before they buy
- Competitive disadvantage

---

## Recommended Implementation: Approach 1

Below are the detailed steps for implementing the hybrid approach.

---

## Steps

### Step 1: Add Subscription Fields to Users

```bash
rails generate migration AddSubscriptionFieldsToUsers \
  subscription_status:string \
  trial_started_at:datetime \
  trial_ends_at:datetime \
  subscription_started_at:datetime \
  subscription_ends_at:datetime \
  payment_provider:string \
  payment_customer_id:string
```

```ruby
class AddSubscriptionFieldsToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :subscription_status, :string, default: 'verified_unsubscribed'
    add_column :users, :trial_started_at, :datetime
    add_column :users, :trial_ends_at, :datetime
    add_column :users, :subscription_started_at, :datetime
    add_column :users, :subscription_ends_at, :datetime
    add_column :users, :payment_provider, :string
    add_column :users, :payment_customer_id, :string
    
    add_index :users, :subscription_status
    add_index :users, :payment_customer_id
  end
end
```

**Subscription Statuses:**
- `unverified` - Email not confirmed (default on signup)
- `verified_unsubscribed` - Email confirmed but no payment
- `trial` - In 24-hour free trial
- `active` - Paid subscription active
- `cancelled` - Subscription cancelled but may have remaining time
- `expired` - Subscription fully expired

### Step 2: Update User Model with Subscription Logic

```ruby
# app/models/user.rb

class User < ApplicationRecord
  # ... existing devise modules ...
  
  # Subscription statuses
  enum subscription_status: {
    unverified: 'unverified',
    verified_unsubscribed: 'verified_unsubscribed',
    trial: 'trial',
    active: 'active',
    cancelled: 'cancelled',
    expired: 'expired'
  }
  
  # Callbacks
  after_confirmation :set_verified_status
  
  # Check if user can access the service
  def can_access_service?
    case subscription_status
    when 'trial'
      trial_active?
    when 'active'
      subscription_active?
    else
      false
    end
  end
  
  # Check if trial is still valid
  def trial_active?
    trial? && trial_ends_at.present? && Time.current < trial_ends_at
  end
  
  # Check if subscription is still valid
  def subscription_active?
    active? && subscription_ends_at.present? && Time.current < subscription_ends_at
  end
  
  # Start the 24-hour free trial
  def start_trial!
    update!(
      subscription_status: :trial,
      trial_started_at: Time.current,
      trial_ends_at: 24.hours.from_now
    )
  end
  
  # Activate subscription after payment
  def activate_subscription!(provider:, customer_id:, duration: 1.month)
    update!(
      subscription_status: :active,
      subscription_started_at: Time.current,
      subscription_ends_at: duration.from_now,
      payment_provider: provider,
      payment_customer_id: customer_id
    )
  end
  
  # Block login for unverified or unsubscribed users
  def active_for_authentication?
    super && can_access_service_or_needs_setup?
  end
  
  def inactive_message
    if !confirmed?
      :unconfirmed
    elsif verified_unsubscribed?
      :not_subscribed
    elsif trial? && !trial_active?
      :trial_expired
    elsif !can_access_service?
      :subscription_expired
    else
      super
    end
  end
  
  private
  
  def can_access_service_or_needs_setup?
    # Allow login if they can access service OR if they need to set up payment/trial
    can_access_service? || verified_unsubscribed?
  end
  
  def set_verified_status
    update(subscription_status: :verified_unsubscribed) if unverified?
  end
end
```

### Step 3: Install DodoPayments Gem

```bash
# Add to Gemfile
gem 'dodo_payments', '~> 1.0'

# Or if using Stripe as an alternative:
# gem 'stripe', '~> 10.0'

bundle install
```

### Step 4: Configure DodoPayments

```ruby
# config/initializers/dodo_payments.rb

DodoPayments.configure do |config|
  config.api_key = Rails.application.credentials.dig(:dodo_payments, :api_key)
  config.webhook_secret = Rails.application.credentials.dig(:dodo_payments, :webhook_secret)
end
```

```bash
# Store credentials
rails credentials:edit

# Add:
# dodo_payments:
#   api_key: your_api_key_here
#   webhook_secret: your_webhook_secret_here
```

### Step 5: Create Subscription Controller

```ruby
# app/controllers/subscriptions_controller.rb

class SubscriptionsController < ApplicationController
  before_action :authenticate_user!
  before_action :ensure_verified, only: [:start_trial, :create]
  
  def new
    # Show subscription plans and trial option
    @plans = fetch_subscription_plans
  end
  
  def start_trial
    if current_user.can_access_service?
      redirect_to root_path, alert: 'You already have access.'
      return
    end
    
    if current_user.trial_started_at.present?
      redirect_to new_subscription_path, alert: 'Trial already used. Please subscribe.'
      return
    end
    
    current_user.start_trial!
    redirect_to root_path, notice: 'Your 24-hour free trial has started!'
  end
  
  def create
    # Create payment session with DodoPayments
    payment_session = DodoPayments::Checkout.create(
      customer_email: current_user.email,
      plan_id: params[:plan_id],
      success_url: subscriptions_success_url,
      cancel_url: subscriptions_cancel_url,
      metadata: {
        user_id: current_user.id
      }
    )
    
    redirect_to payment_session.url, allow_other_host: true
  end
  
  def success
    @message = 'Payment successful! Your subscription is now active.'
  end
  
  def cancel
    @message = 'Payment cancelled. You can try again anytime.'
  end
  
  private
  
  def ensure_verified
    unless current_user.confirmed?
      redirect_to root_path, alert: 'Please verify your email first.'
    end
  end
  
  def fetch_subscription_plans
    # Fetch from DodoPayments or define locally
    [
      { id: 'monthly', name: 'Monthly Plan', price: 9.99 },
      { id: 'yearly', name: 'Yearly Plan', price: 99.99 }
    ]
  end
end
```

### Step 6: Create Webhooks Controller

```ruby
# app/controllers/webhooks/dodo_payments_controller.rb

module Webhooks
  class DodoPaymentsController < ApplicationController
    skip_before_action :verify_authenticity_token
    
    def create
      payload = request.body.read
      sig_header = request.headers['Dodo-Signature']
      
      begin
        event = DodoPayments::Webhook.construct_event(
          payload, sig_header, Rails.application.credentials.dig(:dodo_payments, :webhook_secret)
        )
      rescue JSON::ParserError, DodoPayments::SignatureVerificationError => e
        render json: { error: e.message }, status: :bad_request
        return
      end
      
      handle_event(event)
      
      render json: { received: true }, status: :ok
    end
    
    private
    
    def handle_event(event)
      case event['type']
      when 'payment.success'
        handle_payment_success(event['data'])
      when 'subscription.created'
        handle_subscription_created(event['data'])
      when 'subscription.cancelled'
        handle_subscription_cancelled(event['data'])
      when 'subscription.expired'
        handle_subscription_expired(event['data'])
      end
    end
    
    def handle_payment_success(data)
      user = User.find_by(id: data['metadata']['user_id'])
      return unless user
      
      user.activate_subscription!(
        provider: 'dodo_payments',
        customer_id: data['customer_id'],
        duration: plan_duration(data['plan_id'])
      )
    end
    
    def handle_subscription_created(data)
      # Update user subscription status
    end
    
    def handle_subscription_cancelled(data)
      user = User.find_by(payment_customer_id: data['customer_id'])
      user&.update(subscription_status: :cancelled)
    end
    
    def handle_subscription_expired(data)
      user = User.find_by(payment_customer_id: data['customer_id'])
      user&.update(subscription_status: :expired)
    end
    
    def plan_duration(plan_id)
      case plan_id
      when 'monthly' then 1.month
      when 'yearly' then 1.year
      else 1.month
      end
    end
  end
end
```

### Step 7: Add Routes

```ruby
# config/routes.rb

Rails.application.routes.draw do
  # ... existing routes ...
  
  resources :subscriptions, only: [:new, :create] do
    collection do
      post :start_trial
      get :success
      get :cancel
    end
  end
  
  namespace :webhooks do
    post 'dodo_payments', to: 'dodo_payments#create'
  end
end
```

### Step 8: Create Access Control Concerns

```ruby
# app/controllers/concerns/subscription_required.rb

module SubscriptionRequired
  extend ActiveSupport::Concern
  
  included do
    before_action :check_subscription_access
  end
  
  private
  
  def check_subscription_access
    return if current_user&.can_access_service?
    
    if current_user&.verified_unsubscribed?
      redirect_to new_subscription_path, alert: 'Please start your free trial or subscribe to continue.'
    else
      redirect_to root_path, alert: 'Your subscription has expired. Please renew to continue.'
    end
  end
end
```

### Step 9: Protect Resource Controllers

```ruby
# app/controllers/projects_controller.rb
class ProjectsController < ApplicationController
  include SubscriptionRequired
  # ... rest of controller ...
end

# app/controllers/containers_controller.rb
class ContainersController < ApplicationController
  include SubscriptionRequired
  # ... rest of controller ...
end
```

### Step 10: Update Devise Locale Messages

```yaml
# config/locales/devise.en.yml
en:
  devise:
    failure:
      unconfirmed: 'Please check your email and confirm your account before logging in.'
      not_subscribed: 'Please start your free trial or subscribe to access the service.'
      trial_expired: 'Your free trial has expired. Please subscribe to continue.'
      subscription_expired: 'Your subscription has expired. Please renew to continue.'
```

### Step 11: Create Migration to Set Default Status

```ruby
# Set existing users to appropriate status
User.where(subscription_status: nil).update_all(subscription_status: 'unverified')
User.where.not(confirmed_at: nil).where(subscription_status: 'unverified')
    .update_all(subscription_status: 'verified_unsubscribed')
```

---

## Alternative: Rate Limiting Approach (If Payment Not Desired)

If you prefer not to require payment, implement aggressive rate limiting:

### Add Rack::Attack for Rate Limiting

```ruby
# Gemfile
gem 'rack-attack'

# config/initializers/rack_attack.rb
class Rack::Attack
  # Throttle all requests per IP
  throttle('req/ip', limit: 300, period: 5.minutes) do |req|
    req.ip unless req.path.start_with?('/assets')
  end
  
  # Throttle API requests per user
  throttle('api/user', limit: 100, period: 1.hour) do |req|
    req.env['warden']&.user&.id if req.path.start_with?('/api/')
  end
  
  # Throttle container creation
  throttle('containers/user', limit: 5, period: 1.hour) do |req|
    if req.path == '/containers' && req.post?
      req.env['warden']&.user&.id
    end
  end
end
```

---

## Test Cases

```ruby
# spec/models/user_spec.rb

RSpec.describe User, type: :model do
  describe 'subscription statuses' do
    let(:user) { create(:user, :unconfirmed) }
    
    it 'defaults to unverified status' do
      expect(user.subscription_status).to eq('unverified')
    end
    
    it 'changes to verified_unsubscribed after confirmation' do
      user.confirm
      expect(user.subscription_status).to eq('verified_unsubscribed')
    end
  end
  
  describe '#can_access_service?' do
    it 'returns false for unverified users' do
      user = create(:user, :unconfirmed)
      expect(user.can_access_service?).to be false
    end
    
    it 'returns false for verified but unsubscribed users' do
      user = create(:user, subscription_status: :verified_unsubscribed)
      expect(user.can_access_service?).to be false
    end
    
    it 'returns true for users in active trial' do
      user = create(:user, subscription_status: :trial, trial_ends_at: 30.minutes.from_now)
      expect(user.can_access_service?).to be true
    end
    
    it 'returns false for users with expired trial' do
      user = create(:user, subscription_status: :trial, trial_ends_at: 1.minute.ago)
      expect(user.can_access_service?).to be false
    end
    
    it 'returns true for users with active subscription' do
      user = create(:user, subscription_status: :active, subscription_ends_at: 1.week.from_now)
      expect(user.can_access_service?).to be true
    end
  end
  
  describe '#start_trial!' do
    let(:user) { create(:user, subscription_status: :verified_unsubscribed) }
    
    it 'starts a 1-hour trial' do
      expect {
        user.start_trial!
      }.to change { user.subscription_status }.to('trial')
      
      expect(user.trial_started_at).to be_within(1.second).of(Time.current)
      expect(user.trial_ends_at).to be_within(1.second).of(24.hours.from_now)
    end
  end
  
  describe '#activate_subscription!' do
    let(:user) { create(:user, subscription_status: :verified_unsubscribed) }
    
    it 'activates subscription for specified duration' do
      user.activate_subscription!(
        provider: 'dodo_payments',
        customer_id: 'cust_123',
        duration: 1.month
      )
      
      expect(user.subscription_status).to eq('active')
      expect(user.payment_provider).to eq('dodo_payments')
      expect(user.payment_customer_id).to eq('cust_123')
      expect(user.subscription_ends_at).to be_within(1.second).of(1.month.from_now)
    end
  end
  
  describe '#active_for_authentication?' do
    it 'blocks unverified users from logging in' do
      user = create(:user, :unconfirmed)
      expect(user.active_for_authentication?).to be false
    end
    
    it 'allows verified_unsubscribed users to login (to set up payment)' do
      user = create(:user, subscription_status: :verified_unsubscribed)
      expect(user.active_for_authentication?).to be true
    end
    
    it 'allows trial users with active trial to login' do
      user = create(:user, subscription_status: :trial, trial_ends_at: 30.minutes.from_now)
      expect(user.active_for_authentication?).to be true
    end
    
    it 'blocks trial users with expired trial' do
      user = create(:user, subscription_status: :trial, trial_ends_at: 1.minute.ago)
      expect(user.active_for_authentication?).to be false
    end
  end
end

# spec/controllers/subscriptions_controller_spec.rb

RSpec.describe SubscriptionsController, type: :controller do
  let(:user) { create(:user, subscription_status: :verified_unsubscribed) }
  
  before { sign_in user }
  
  describe 'POST #start_trial' do
    it 'starts the free trial for eligible users' do
      expect {
        post :start_trial
      }.to change { user.reload.subscription_status }.to('trial')
      
      expect(response).to redirect_to(root_path)
      expect(flash[:notice]).to match(/trial has started/)
    end
    
    it 'prevents starting trial twice' do
      user.start_trial!
      
      post :start_trial
      
      expect(response).to redirect_to(new_subscription_path)
      expect(flash[:alert]).to match(/already used/)
    end
  end
end
```

---

## Success Criteria

- [ ] Migration adds subscription-related fields to users table
- [ ] User model includes subscription status enum and helper methods
- [ ] Email verification is required before any access
- [ ] Users cannot login without email verification
- [ ] Verified users can start 1-hour free trial
- [ ] Trial expires after 1 hour and blocks further access
- [ ] DodoPayments integration allows users to subscribe
- [ ] Webhook handler processes payment events correctly
- [ ] Subscribed users can access all resources
- [ ] Protected controllers block access for unsubscribed users
- [ ] All tests pass

---

## Files to Create/Modify

### New Files
- `db/migrate/xxx_add_subscription_fields_to_users.rb`
- `config/initializers/dodo_payments.rb`
- `app/controllers/subscriptions_controller.rb`
- `app/controllers/webhooks/dodo_payments_controller.rb`
- `app/controllers/concerns/subscription_required.rb`
- `app/views/subscriptions/new.html.erb`
- `app/views/subscriptions/success.html.erb`
- `app/views/subscriptions/cancel.html.erb`
- `spec/controllers/subscriptions_controller_spec.rb`
- `spec/requests/webhooks/dodo_payments_spec.rb`

### Modified Files
- `app/models/user.rb` - Add subscription logic
- `config/routes.rb` - Add subscription and webhook routes
- `config/locales/devise.en.yml` - Add custom messages
- `Gemfile` - Add dodo_payments gem
- `app/controllers/projects_controller.rb` - Include SubscriptionRequired
- `app/controllers/containers_controller.rb` - Include SubscriptionRequired
- `spec/models/user_spec.rb` - Add subscription tests

---

## Notes

### Payment Provider Options
If DodoPayments doesn't meet your needs, alternatives include:
- **Stripe** - Most popular, extensive features
- **PayPal** - Widely recognized
- **Paddle** - Handles tax/VAT automatically
- **Razorpay** - Good for India/Asia

### Security Considerations
1. **Webhook Signature Verification** - Always verify webhook signatures
2. **Idempotency** - Handle duplicate webhooks gracefully
3. **Database Transactions** - Use transactions for subscription updates
4. **Logging** - Log all payment events for audit trail
5. **HTTPS Only** - Enforce HTTPS in production

### User Experience Considerations
1. **Clear Messaging** - Explain verification + payment requirement clearly
2. **Trial Timer** - Show remaining trial time in UI
3. **Grace Period** - Consider 24-hour grace period after subscription expiry
4. **Pause Containers** - Don't delete user containers immediately on expiry
5. **Email Reminders** - Send trial expiration and subscription renewal reminders
