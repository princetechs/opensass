# frozen_string_literal: true

class Rack::Attack
  ### Configure Cache ###
  # Use Rails cache by default (SolidCache in production)
  Rack::Attack.cache.store = Rails.cache

  ### Throttle Strategies ###

  # Limit login attempts per email (5 attempts per 20 seconds)
  throttle("logins/email", limit: 5, period: 20.seconds) do |req|
    if req.path == "/users/sign_in" && req.post?
      # Normalize email to prevent bypass via case/whitespace
      req.params.dig("user", "email")&.to_s&.downcase&.strip
    end
  end

  # Limit login attempts per IP (20 attempts per minute)
  throttle("logins/ip", limit: 20, period: 1.minute) do |req|
    if req.path == "/users/sign_in" && req.post?
      req.ip
    end
  end

  # Password reset attempts (5 per hour per email)
  throttle("password_resets/email", limit: 5, period: 1.hour) do |req|
    if req.path == "/users/password" && req.post?
      req.params.dig("user", "email")&.to_s&.downcase&.strip
    end
  end

  # Registration attempts (5 per hour per IP)
  throttle("registrations/ip", limit: 5, period: 1.hour) do |req|
    if req.path == "/users" && req.post?
      req.ip
    end
  end

  # General API rate limit per token (1000 requests per hour)
  throttle("api/token", limit: 1000, period: 1.hour) do |req|
    if req.path.start_with?("/api/")
      # Extract token from Authorization header
      req.env["HTTP_AUTHORIZATION"]&.split(" ")&.last
    end
  end

  # General requests per IP - backstop (300 per 5 minutes)
  throttle("req/ip", limit: 300, period: 5.minutes) do |req|
    req.ip unless req.path.start_with?("/assets", "/up")
  end

  ### Custom Responses ###
  self.throttled_responder = lambda do |env|
    match_data = env["rack.attack.match_data"] || {}
    retry_after = match_data[:period]

    [
      429,
      {
        "Content-Type" => "application/json",
        "Retry-After" => retry_after.to_s
      },
      [ { error: "Rate limit exceeded. Try again later.", retry_after: retry_after }.to_json ]
    ]
  end
end

# Log throttled requests
ActiveSupport::Notifications.subscribe("throttle.rack_attack") do |_name, _start, _finish, _id, payload|
  req = payload[:request]
  discriminator = req.env["rack.attack.match_discriminator"]
  Rails.logger.warn "[Rack::Attack] Throttled #{discriminator} #{req.ip} #{req.request_method} #{req.path}"
end
