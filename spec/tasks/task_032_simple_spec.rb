# frozen_string_literal: true

require 'rails_helper'

RSpec.describe "Task 032: Cancel Subscription (Simple)", type: :routing do
  describe "Route exists" do
    it "has cancel_subscriptions_path defined" do
      expect { cancel_subscriptions_path }.not_to raise_error
    end

    it "routes DELETE /subscriptions/cancel to subscriptions#cancel" do
      expect(delete: "/subscriptions/cancel").to route_to(
        controller: "subscriptions",
        action: "cancel"
      )
    end
  end

  describe "Dodo::Client#cancel_subscription method" do
    it "has the cancel_subscription method defined" do
      client = Dodo::Client.new
      expect(client).to respond_to(:cancel_subscription)
    end
  end
end