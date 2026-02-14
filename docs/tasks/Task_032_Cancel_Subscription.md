# Task 032: Cancel Subscription

## Objective
Allow users to cancel their Dodo Payments subscription from the dashboard. When cancelled, the subscription remains active until the end of the billing period, then the user's projects are stopped.

## Prerequisites
- Task 031 (Signup Verification & Payment-Gated Access)
- Dodo Payments integration (webhooks)
- User subscription fields (subscription_status, subscription_ends_at, etc.)

## Steps

### 1. Add cancel subscription route
Add `DELETE /subscriptions/cancel` to routes.

### 2. Add cancel action to SubscriptionsController
- Verify user has an active subscription
- Call Dodo Payments API to cancel the subscription
- Update user's subscription_status to "cancelled"
- Flash notice: "Your subscription has been cancelled. You'll have access until [end date]."
- Redirect to dashboard

### 3. Add cancel button to project show page
- Show "Cancel Subscription" link in project settings or dashboard
- Confirm dialog: "Are you sure? Your projects will stop at the end of the billing period."

### 4. Handle Dodo webhook for subscription.cancelled
- Update user subscription_status to "cancelled"
- Set subscription_ends_at from webhook data

### 5. Handle subscription expiry
- When subscription_ends_at passes, stop running containers
- Update project status accordingly

## Test Cases

```ruby
# spec/tasks/task_032_spec.rb

require 'rails_helper'

RSpec.describe "Task 032: Cancel Subscription", type: :request do
  let(:user) { create(:user, subscription_status: "active", subscription_ends_at: 30.days.from_now, payment_customer_id: "cust_123") }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }

  before { sign_in user }

  describe "DELETE /subscriptions/cancel" do
    context "with active subscription" do
      before do
        allow_any_instance_of(Dodo::Client).to receive(:cancel_subscription).and_return(true)
      end

      it "cancels the subscription" do
        delete cancel_subscriptions_path
        user.reload
        expect(user.subscription_status).to eq("cancelled")
      end

      it "redirects to dashboard with notice" do
        delete cancel_subscriptions_path
        expect(response).to redirect_to(dashboard_path)
        follow_redirect!
        expect(response.body).to include("cancelled")
      end
    end

    context "without active subscription" do
      let(:user) { create(:user, subscription_status: "unverified") }

      it "redirects with alert" do
        delete cancel_subscriptions_path
        expect(response).to redirect_to(dashboard_path)
      end
    end
  end

  describe "Cancel button visibility" do
    it "shows cancel option on dashboard for active subscribers" do
      get dashboard_path
      expect(response.body).to include("Cancel Subscription")
    end

    it "does not show cancel for unsubscribed users" do
      user.update(subscription_status: "unverified")
      get dashboard_path
      expect(response.body).not_to include("Cancel Subscription")
    end
  end
end
```

## Success Criteria
- [ ] `DELETE /subscriptions/cancel` route exists
- [ ] Active subscribers can cancel via the UI
- [ ] Dodo API is called to cancel the subscription
- [ ] User status updates to "cancelled"
- [ ] Cancel button visible only for active/trial subscribers
- [ ] Confirmation dialog prevents accidental cancellation
- [ ] All test cases pass: `bundle exec rspec spec/tasks/task_032_spec.rb`
