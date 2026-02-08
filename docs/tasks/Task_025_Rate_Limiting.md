# Task 025: Rate Limiting Configuration

## Objective
Configure `rack-attack` to protect against abuse, brute-force attacks, and API scraping.

## Prerequisites
- `rack-attack` gem installed (already in Gemfile)

## Current State
- Gem is installed but no initializer or configuration exists.

---

## Steps

### Step 1: Create Rack Attack Initializer

```ruby
# config/initializers/rack_attack.rb
class Rack::Attack
  ### Configure Cache ###
  # Use Rails cache by default (SolidCache in production)
  Rack::Attack.cache.store = Rails.cache

  ### Throttle Strategies ###

  # Limit login attempts per email/IP
  throttle('logins/email', limit: 5, period: 20.seconds) do |req|
    if req.path == '/users/sign_in' && req.post?
      req.params.dig('user', 'email')&.downcase&.strip
    end
  end

  throttle('logins/ip', limit: 20, period: 1.minute) do |req|
    if req.path == '/users/sign_in' && req.post?
      req.ip
    end
  end

  # Password reset attempts
  throttle('password_resets/email', limit: 5, period: 1.hour) do |req|
    if req.path == '/users/password' && req.post?
      req.params.dig('user', 'email')&.downcase&.strip
    end
  end

  # General API rate limit per token
  throttle('api/token', limit: 1000, period: 1.hour) do |req|
    if req.path.start_with?('/api/')
      req.env['HTTP_AUTHORIZATION']&.split(' ')&.last
    end
  end

  # General requests per IP (backstop)
  throttle('req/ip', limit: 300, period: 5.minutes) do |req|
    req.ip unless req.path.start_with?('/assets')
  end

  ### Custom Responses ###
  self.throttled_responder = lambda do |env|
    retry_after = (env['rack.attack.match_data'] || {})[:period]
    [
      429,
      {
        'Content-Type' => 'application/json',
        'Retry-After' => retry_after.to_s
      },
      [{ error: 'Rate limit exceeded. Try again later.' }.to_json]
    ]
  end

  ### Blocklist Known Bad IPs (optional) ###
  # blocklist('block bad ips') do |req|
  #   BadIp.exists?(req.ip)
  # end
end
```

### Step 2: Enable in Application

```ruby
# config/application.rb
config.middleware.use Rack::Attack
```

### Step 3: Add Logging (Optional)

```ruby
ActiveSupport::Notifications.subscribe("rack.attack") do |name, start, finish, request_id, payload|
  req = payload[:request]
  Rails.logger.warn "[Rack::Attack] Throttled #{req.ip}: #{req.path}"
end
```

---

## Test Cases

```ruby
RSpec.describe "Rate Limiting" do
  it "throttles excessive login attempts" do
    6.times do
      post '/users/sign_in', params: { user: { email: 'test@example.com', password: 'wrong' } }
    end
    expect(response.status).to eq(429)
  end
end
```

---

## Success Criteria

- [ ] `config/initializers/rack_attack.rb` exists
- [ ] Login attempts are throttled (5/20s per email)
- [ ] API requests are throttled (1000/hour per token)
- [ ] General requests are throttled (300/5min per IP)
- [ ] 429 response includes `Retry-After` header
