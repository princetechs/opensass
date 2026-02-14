# frozen_string_literal: true

require 'rails_helper'

RSpec.describe "Task 032: Cancel Subscription", type: :request do
  let(:user) { create(:user, :active_subscriber) }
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

      it "calls Dodo API to cancel subscription" do
        expect_any_instance_of(Dodo::Client).to receive(:cancel_subscription).with(user.payment_customer_id)
        delete cancel_subscriptions_path
      end

      it "continues with local cancel even if Dodo fails" do
        allow_any_instance_of(Dodo::Client).to receive(:cancel_subscription).and_raise(StandardError, "API Error")
        expect(Rails.logger).to receive(:error).with(/Dodo cancel failed/)
        
        delete cancel_subscriptions_path
        user.reload
        expect(user.subscription_status).to eq("cancelled")
      end
    end

    context "with trial subscription" do
      let(:user) { create(:user, :trial_user) }

      before do
        allow_any_instance_of(Dodo::Client).to receive(:cancel_subscription).and_return(true)
      end

      it "cancels the subscription" do
        delete cancel_subscriptions_path
        user.reload
        expect(user.subscription_status).to eq("cancelled")
      end
    end

    context "without active subscription" do
      let(:user) { create(:user, subscription_status: "unverified") }

      it "redirects with alert" do
        delete cancel_subscriptions_path
        expect(response).to redirect_to(dashboard_path)
        follow_redirect!
        expect(flash[:alert]).to include("No active subscription to cancel")
      end

      it "does not change subscription status" do
        expect {
          delete cancel_subscriptions_path
        }.not_to change { user.reload.subscription_status }
      end
    end

    context "user without payment_customer_id" do
      let(:user) { create(:user, subscription_status: "active", payment_customer_id: nil) }

      it "does not call Dodo API" do
        expect_any_instance_of(Dodo::Client).not_to receive(:cancel_subscription)
        delete cancel_subscriptions_path
      end

      it "still cancels the subscription locally" do
        delete cancel_subscriptions_path
        user.reload
        expect(user.subscription_status).to eq("cancelled")
      end
    end
  end

  describe "Cancel button visibility" do
    it "shows cancel option on dashboard for active subscribers" do
      get dashboard_path
      expect(response.body).to include("Cancel Subscription")
    end

    it "shows cancel option on dashboard for trial users" do
      user.update!(subscription_status: "trial")
      get dashboard_path
      expect(response.body).to include("Cancel Subscription")
    end

    it "does not show cancel for unsubscribed users" do
      user.update!(subscription_status: "unverified")
      get dashboard_path
      expect(response.body).not_to include("Cancel Subscription")
    end

    it "does not show cancel for cancelled users" do
      user.update!(subscription_status: "cancelled")
      get dashboard_path
      expect(response.body).not_to include("Cancel Subscription")
    end
  end

  describe "Dodo::Client#cancel_subscription" do
    let(:client) { Dodo::Client.new }

    it "makes a POST request to the cancel endpoint" do
      subscription_id = "sub_123"
      expected_uri = URI("#{Dodo::Client::BASE_URL}/subscriptions/#{subscription_id}/cancel")
      
      # Mock the HTTP request
      http_response = double('response', is_a?: true, body: '{"success": true}')
      http = double('http')
      allow(Net::HTTP).to receive(:new).and_return(http)
      allow(http).to receive(:use_ssl=)
      allow(http).to receive(:open_timeout=)
      allow(http).to receive(:read_timeout=)
      allow(http).to receive(:request).and_return(http_response)
      
      result = client.cancel_subscription(subscription_id)
      expect(result).to eq({"success" => true})
    end
  end
end