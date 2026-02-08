# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 025: Rate Limiting" do
  describe "Rack::Attack configuration" do
    it "has throttle rules configured" do
      expect(Rack::Attack.throttles.keys).to include(
        "logins/email",
        "logins/ip",
        "password_resets/email",
        "registrations/ip",
        "api/token",
        "req/ip"
      )
    end

    it "has a custom throttled responder" do
      expect(Rack::Attack.throttled_responder).to be_present
    end

    describe "throttle configurations" do
      it "limits login attempts by email to 5 per 20 seconds" do
        throttle = Rack::Attack.throttles["logins/email"]
        expect(throttle.limit).to eq(5)
        expect(throttle.period).to eq(20.seconds)
      end

      it "limits login attempts by IP to 20 per minute" do
        throttle = Rack::Attack.throttles["logins/ip"]
        expect(throttle.limit).to eq(20)
        expect(throttle.period).to eq(1.minute)
      end

      it "limits password reset attempts to 5 per hour" do
        throttle = Rack::Attack.throttles["password_resets/email"]
        expect(throttle.limit).to eq(5)
        expect(throttle.period).to eq(1.hour)
      end

      it "limits registration attempts to 5 per hour" do
        throttle = Rack::Attack.throttles["registrations/ip"]
        expect(throttle.limit).to eq(5)
        expect(throttle.period).to eq(1.hour)
      end

      it "limits API requests per token to 1000 per hour" do
        throttle = Rack::Attack.throttles["api/token"]
        expect(throttle.limit).to eq(1000)
        expect(throttle.period).to eq(1.hour)
      end

      it "limits general requests per IP to 300 per 5 minutes" do
        throttle = Rack::Attack.throttles["req/ip"]
        expect(throttle.limit).to eq(300)
        expect(throttle.period).to eq(5.minutes)
      end
    end
  end
end
