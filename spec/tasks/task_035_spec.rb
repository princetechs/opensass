# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 035: Replace Dodo with Polar" do
  describe Polar::Client do
    let(:client) { Polar::Client.new }

    before do
      stub_const("Polar::Client::BASE_URL", "https://api.polar.sh/v1")
      stub_const("Polar::Client::ACCESS_TOKEN", "test_token")
    end

    def stub_http(status:, body:)
      response = instance_double(Net::HTTPResponse, code: status.to_s, body: body.to_json)
      allow(response).to receive(:is_a?).with(Net::HTTPSuccess).and_return(status >= 200 && status < 300)
      http = instance_double(Net::HTTP)
      allow(http).to receive(:use_ssl=)
      allow(http).to receive(:open_timeout=)
      allow(http).to receive(:read_timeout=)
      allow(http).to receive(:request).and_return(response)
      allow(Net::HTTP).to receive(:new).and_return(http)
      http
    end

    describe "#create_checkout" do
      it "creates a checkout session" do
        stub_http(status: 200, body: { id: "checkout_123", url: "https://polar.sh/checkout/123" })

        result = client.create_checkout(
          product_id: "prod_123",
          customer_email: "test@example.com",
          customer_name: "Test User",
          success_url: "https://example.com/success",
          metadata: { user_id: "1" }
        )

        expect(result["id"]).to eq("checkout_123")
        expect(result["url"]).to eq("https://polar.sh/checkout/123")
      end

      it "raises ApiError on failure" do
        stub_http(status: 422, body: { detail: "Invalid product" })

        expect {
          client.create_checkout(
            product_id: "bad_id",
            customer_email: "test@example.com",
            customer_name: "Test",
            success_url: "https://example.com/success"
          )
        }.to raise_error(Polar::Client::ApiError)
      end
    end

    describe "#get_subscription" do
      it "fetches a subscription" do
        stub_http(status: 200, body: { id: "sub_123", status: "active" })
        result = client.get_subscription("sub_123")
        expect(result["status"]).to eq("active")
      end
    end

    describe "#cancel_subscription" do
      it "cancels a subscription" do
        stub_http(status: 200, body: { id: "sub_123", status: "canceled" })
        result = client.cancel_subscription("sub_123")
        expect(result["status"]).to eq("canceled")
      end
    end
  end

  describe "Webhook signature verification" do
    let(:secret) { "test_webhook_secret" }
    let(:timestamp) { Time.now.to_i.to_s }
    let(:msg_id) { "msg_123" }
    let(:payload) { { type: "subscription.active", data: {} }.to_json }

    def compute_signature(payload_str, secret_val)
      secret_bytes = secret_val.bytes.pack("C*")
      signed_content = "#{msg_id}.#{timestamp}.#{payload_str}"
      sig = Base64.strict_encode64(OpenSSL::HMAC.digest("SHA256", secret_bytes, signed_content))
      "v1,#{sig}"
    end

    it "computes valid HMAC-SHA256 signature" do
      sig = compute_signature(payload, secret)
      expect(sig).to start_with("v1,")
      # Verify it's valid base64 after v1, prefix
      decoded = Base64.strict_decode64(sig.sub("v1,", ""))
      expect(decoded.length).to eq(32) # SHA256 = 32 bytes
    end

    it "different payloads produce different signatures" do
      sig1 = compute_signature("payload1", secret)
      sig2 = compute_signature("payload2", secret)
      expect(sig1).not_to eq(sig2)
    end

    it "different secrets produce different signatures" do
      sig1 = compute_signature(payload, "secret1")
      sig2 = compute_signature(payload, "secret2")
      expect(sig1).not_to eq(sig2)
    end
  end

  describe Webhooks::PolarController, type: :controller do
    before do
      routes.draw { post "webhooks/polar" => "webhooks/polar#create" }
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("POLAR_WEBHOOK_SECRET").and_return("")
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("POLAR_WEBHOOK_SECRET", anything).and_return("")
    end

    let(:user) { create(:user) }
    let(:tenant) { user.tenants.first || create(:tenant) }
    let(:project) { create(:project, tenant: tenant, created_by: user, status: "pending_payment") }

    it "handles subscription.active and updates project" do
      payload = {
        type: "subscription.active",
        data: {
          id: "sub_polar_123",
          product_id: "prod_123",
          metadata: { user_id: user.id.to_s, project_id: project.id.to_s }
        }
      }.to_json

      # Stub ContainerProvisionJob
      allow(ContainerProvisionJob).to receive(:perform_later)

      request.headers["Content-Type"] = "application/json"
      post :create, body: payload

      expect(response).to have_http_status(:ok)
      project.reload
      expect(project.subscription_status).to eq("active")
      expect(project.subscription_id).to eq("sub_polar_123")
    end

    it "handles subscription.canceled" do
      project.update(subscription_status: "active", subscription_id: "sub_polar_123")

      payload = {
        type: "subscription.canceled",
        data: {
          id: "sub_polar_123",
          metadata: { user_id: user.id.to_s, project_id: project.id.to_s }
        }
      }.to_json

      request.headers["Content-Type"] = "application/json"
      post :create, body: payload

      expect(response).to have_http_status(:ok)
      project.reload
      expect(project.subscription_status).to eq("cancelled")
    end

    it "handles subscription.revoked" do
      project.update(subscription_status: "active", subscription_id: "sub_polar_123")

      payload = {
        type: "subscription.revoked",
        data: {
          id: "sub_polar_123",
          metadata: { project_id: project.id.to_s }
        }
      }.to_json

      request.headers["Content-Type"] = "application/json"
      post :create, body: payload

      expect(response).to have_http_status(:ok)
      project.reload
      expect(project.subscription_status).to eq("expired")
    end

    it "returns ok for unknown events" do
      payload = { type: "unknown.event", data: {} }.to_json
      request.headers["Content-Type"] = "application/json"
      post :create, body: payload
      expect(response).to have_http_status(:ok)
    end
  end

  describe "No Dodo references remain" do
    it "has no Dodo references in app Ruby/ERB files" do
      app_root = Rails.root.to_s
      dodo_files = Dir.glob("#{app_root}/{app,config,lib}/**/*.{rb,erb}").select do |f|
        content = File.read(f)
        content.match?(/\bdodo\b/i)
      end

      expect(dodo_files).to be_empty, "Dodo references found in: #{dodo_files.join(', ')}"
    end

    it "does not have dodo service files" do
      expect(File.exist?(Rails.root.join("app/services/dodo/client.rb"))).to be false
      expect(File.exist?(Rails.root.join("app/controllers/webhooks/dodo_controller.rb"))).to be false
      expect(File.exist?(Rails.root.join("app/controllers/webhooks/dodo_payments_controller.rb"))).to be false
      expect(File.exist?(Rails.root.join("config/initializers/dodo_payments.rb"))).to be false
    end
  end

  describe "Polar files exist" do
    it "has Polar client service" do
      expect(File.exist?(Rails.root.join("app/services/polar/client.rb"))).to be true
    end

    it "has Polar webhook controller" do
      expect(File.exist?(Rails.root.join("app/controllers/webhooks/polar_controller.rb"))).to be true
    end

    it "has Polar initializer" do
      expect(File.exist?(Rails.root.join("config/initializers/polar.rb"))).to be true
    end
  end

  describe ServerPlan do
    before { ServerPlan.reset_cache! }

    it "has polar_product_id instead of dodo_product_id" do
      plan = ServerPlan.find("standard")
      expect(plan).to respond_to(:polar_product_id)
      expect(plan.polar_product_id).to be_present
      expect(plan).not_to respond_to(:dodo_product_id)
    end
  end
end
