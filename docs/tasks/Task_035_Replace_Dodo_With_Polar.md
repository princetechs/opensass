# Task 035: Replace Dodo Payments with Polar.sh

## Objective
Replace Dodo Payments (declined our product category) with Polar.sh as the payment/subscription provider. Polar is a Merchant of Record (handles global taxes) at 4% + 40¢ per transaction. Maintain the same user flow: choose plan → checkout → webhook → provision.

## Prerequisites
- [ ] **Sandip**: Create Polar.sh organization account at https://polar.sh
- [ ] **Sandip**: Create 2 products in Polar dashboard:
  - **Standard** — $49/month recurring, 1-day free trial
  - **Pro** — $65/month recurring, 1-day free trial
- [ ] **Sandip**: Generate Organization Access Token (OAT) from Polar dashboard
- [ ] **Sandip**: Create webhook endpoint in Polar dashboard pointing to `https://1mins.in/webhooks/polar`
  - Format: Raw (JSON)
  - Set a webhook secret (save it)
  - Subscribe to events: `subscription.created`, `subscription.updated`, `subscription.active`, `subscription.canceled`, `subscription.revoked`, `checkout.created`, `checkout.updated`
- [ ] **Sandip**: Provide these values:
  - `POLAR_ACCESS_TOKEN` (OAT: `polar_oat_...`)
  - `POLAR_WEBHOOK_SECRET`
  - `POLAR_PRODUCT_STANDARD` (product ID for Standard plan)
  - `POLAR_PRODUCT_PRO` (product ID for Pro plan)
  - `POLAR_ORGANIZATION_ID`

## Steps

### Step 1: Create Polar Client Service
Create `app/services/polar/client.rb` — REST client using Polar API v1.

- Base URL: `https://api.polar.sh/v1` (production) / `https://sandbox-api.polar.sh/v1` (sandbox)
- Auth: `Authorization: Bearer <OAT>`
- Methods:
  - `create_checkout(product_id:, customer_email:, customer_name:, metadata:, success_url:)` → POST `/v1/checkouts/custom/`
  - `get_subscription(subscription_id)` → GET `/v1/subscriptions/{id}`
  - `cancel_subscription(subscription_id)` → DELETE `/v1/subscriptions/{id}`
  - `list_subscriptions(customer_email:)` → GET `/v1/subscriptions/?customer_email=...`

### Step 2: Create Polar Webhook Controller
Create `app/controllers/webhooks/polar_controller.rb`

- Validate webhook signature using Standard Webhooks spec (HMAC-SHA256 with base64)
- Handle events:
  - `subscription.active` → activate user subscription, trigger container provisioning
  - `subscription.canceled` → mark subscription cancelled
  - `subscription.revoked` → expire subscription, stop container
  - `checkout.updated` (status: succeeded) → update payment tracking
- Extract `metadata.user_id` and `metadata.project_id` from webhook payload
- Map Polar `product_id` to our server plan

### Step 3: Update SubscriptionsController
- Replace Dodo checkout creation with Polar checkout
- Use `Polar::Client#create_checkout` with product ID from server plan
- Pass `metadata: { user_id:, project_id: }` for webhook correlation
- Redirect user to Polar checkout URL

### Step 4: Update Project Creation Flow
- In `ProjectsController#create`, after project creation:
  - Create Polar checkout session with the selected plan's product ID
  - Redirect to Polar checkout URL
  - On webhook callback, trigger `ContainerProvisionJob`

### Step 5: Update Cancel/Reactivate Flow
- `ProjectsController#cancel_subscription` → call `Polar::Client#cancel_subscription`
- Reactivation: Create new checkout session (Polar doesn't support reactivation via API — user re-subscribes)

### Step 6: Update Environment Config
- Remove all `DODO_*` env vars from `.env`
- Add `POLAR_*` env vars
- Remove `config/initializers/dodo_payments.rb`
- Create `config/initializers/polar.rb`

### Step 7: Update Routes
- Remove `/webhooks/dodo_payments` route
- Add `post '/webhooks/polar', to: 'webhooks/polar#create'`
- Keep subscription routes as-is

### Step 8: Cleanup Dodo Code
- Remove `app/services/dodo/client.rb`
- Remove `app/controllers/webhooks/dodo_controller.rb`
- Remove `app/controllers/webhooks/dodo_payments_controller.rb`
- Remove `config/initializers/dodo_payments.rb`
- Remove Dodo gem from Gemfile if present
- Update `app/views/pages/privacy.html.erb` and `terms.html.erb` — replace Dodo references with Polar
- Update `app/views/subscriptions/new.html.erb` — update payment provider references

### Step 9: Update Server Plan Model
- Update `ServerPlan` to store `polar_product_id` instead of `dodo_product_id`
- Seed/update plans with Polar product IDs

### Step 10: Webhook Signature Verification
Polar uses Standard Webhooks spec:
- Headers: `webhook-id`, `webhook-timestamp`, `webhook-signature`
- Signature: Base64(HMAC-SHA256(secret, "#{webhook_id}.#{webhook_timestamp}.#{body}"))
- Use `standardwebhooks` gem or implement manually

## Test Cases

### Unit Tests (`spec/tasks/task_035_spec.rb`)

```ruby
# Polar Client
- creates checkout session with correct params
- handles API errors gracefully
- cancels subscription

# Polar Webhook Controller
- rejects requests with invalid signature
- handles subscription.active → activates user
- handles subscription.canceled → cancels subscription
- handles subscription.revoked → expires subscription
- ignores unknown event types
- extracts metadata correctly

# Subscription Flow
- redirects to Polar checkout URL on plan selection
- cancel calls Polar API and updates local status

# Cleanup
- no Dodo references remain in codebase (except git history)
```

## Success Criteria
- [ ] All Dodo code removed
- [ ] Polar client service working with API
- [ ] Webhook endpoint receiving and processing events
- [ ] Signature verification working
- [ ] Checkout flow: select plan → redirect to Polar → pay → webhook → provision
- [ ] Cancel flow: cancel → Polar API → webhook → update status
- [ ] Privacy/Terms pages updated
- [ ] All tests passing
- [ ] E2E test with Polar sandbox

## Polar API Reference
- Docs: https://polar.sh/docs
- API: https://api.polar.sh/v1
- Sandbox: https://sandbox-api.polar.sh/v1
- Webhooks: Standard Webhooks spec (https://www.standardwebhooks.com/)
- Subscription statuses: `incomplete`, `active`, `canceled`, `incomplete_expired`, `past_due`, `unpaid`, `trialing`
