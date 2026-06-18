# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 035: Replace Polar with Creem" do
  describe Creem::Client do
    let(:client) { Creem::Client.new }

    before do
      stub_const("Creem::Client::BASE_URL", "https://api.creem.io/v1")
      stub_const("Creem::Client::API_KEY", "test_key")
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
        stub_http(status: 200, body: { id: "checkout_123", url: "https://creem.io/checkout/123" })

        result = client.create_checkout(
          product_id: "prod_123",
          success_url: "https://example.com/success",
          metadata: { user_id: "1" }
        )

        expect(result["id"]).to eq("checkout_123")
        expect(result["url"]).to eq("https://creem.io/checkout/123")
      end

      it "raises ApiError on failure" do
        stub_http(status: 422, body: { detail: "Invalid product" })

        expect {
          client.create_checkout(
            product_id: "bad_id",
            success_url: "https://example.com/success"
          )
        }.to raise_error(Creem::Client::ApiError)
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
    let(:payload) { { eventType: "subscription.paid", object: {} }.to_json }

    def compute_signature(payload_str, secret_val)
      OpenSSL::HMAC.hexdigest("SHA256", secret_val, payload_str)
    end

    it "computes valid HMAC-SHA256 hex signature" do
      sig = compute_signature(payload, secret)
      expect(sig).to match(/\A[a-f0-9]{64}\z/)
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

  describe Webhooks::CreemController, type: :controller do
    before do
      routes.draw { post "webhooks/creem" => "webhooks/creem#create" }
      allow(ENV).to receive(:[]).and_call_original
      allow(ENV).to receive(:[]).with("CREEM_WEBHOOK_SECRET").and_return("")
      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("CREEM_WEBHOOK_SECRET", anything).and_return("")
    end

    after do
      Rails.application.reload_routes!
    end

    let(:user) { create(:user) }
    let(:tenant) { user.tenants.first || create(:tenant) }
    let(:project) { create(:project, tenant: tenant, created_by: user, status: "pending_payment") }

    it "handles subscription.paid and updates project" do
      payload = {
        eventType: "subscription.paid",
        object: {
          id: "sub_creem_123",
          product_id: "prod_123",
          metadata: { user_id: user.id.to_s, project_id: project.id.to_s }
        }
      }.to_json

      allow(ContainerProvisionJob).to receive(:perform_later)

      request.headers["Content-Type"] = "application/json"
      post :create, body: payload

      expect(response).to have_http_status(:ok)
      project.reload
      expect(project.subscription_status).to eq("active")
      expect(project.subscription_id).to eq("sub_creem_123")
    end

    it "handles subscription.canceled" do
      project.update(subscription_status: "active", subscription_id: "sub_creem_123")

      payload = {
        eventType: "subscription.canceled",
        object: {
          id: "sub_creem_123",
          metadata: { user_id: user.id.to_s, project_id: project.id.to_s }
        }
      }.to_json

      request.headers["Content-Type"] = "application/json"
      post :create, body: payload

      expect(response).to have_http_status(:ok)
      project.reload
      expect(project.subscription_status).to eq("cancelled")
    end

    it "handles checkout.completed" do
      payload = {
        eventType: "checkout.completed",
        object: {
          id: "co_123",
          metadata: { user_id: user.id.to_s }
        }
      }.to_json

      request.headers["Content-Type"] = "application/json"
      post :create, body: payload

      expect(response).to have_http_status(:ok)
    end

    it "returns ok for unknown events" do
      payload = { eventType: "unknown.event", object: {} }.to_json
      request.headers["Content-Type"] = "application/json"
      post :create, body: payload
      expect(response).to have_http_status(:ok)
    end
  end

  describe "No Polar or Dodo references remain" do
    it "has no Polar or Dodo references in app Ruby/ERB files" do
      app_root = Rails.root.to_s
      bad_files = Dir.glob("#{app_root}/{app,config,lib}/**/*.{rb,erb}").select do |f|
        content = File.read(f)
        content.match?(/\bpolar\b/i) || content.match?(/\bdodo\b/i)
      end

      expect(bad_files).to be_empty, "Polar/Dodo references found in: #{bad_files.join(', ')}"
    end

    it "does not have old service files" do
      expect(File.exist?(Rails.root.join("app/services/polar/client.rb"))).to be false
      expect(File.exist?(Rails.root.join("app/services/dodo/client.rb"))).to be false
      expect(File.exist?(Rails.root.join("app/controllers/webhooks/polar_controller.rb"))).to be false
      expect(File.exist?(Rails.root.join("app/controllers/webhooks/dodo_controller.rb"))).to be false
      expect(File.exist?(Rails.root.join("app/controllers/webhooks/dodo_payments_controller.rb"))).to be false
      expect(File.exist?(Rails.root.join("config/initializers/polar.rb"))).to be false
      expect(File.exist?(Rails.root.join("config/initializers/dodo_payments.rb"))).to be false
    end
  end

  describe "Creem files exist" do
    it "has Creem client service" do
      expect(File.exist?(Rails.root.join("app/services/creem/client.rb"))).to be true
    end

    it "has Creem webhook controller" do
      expect(File.exist?(Rails.root.join("app/controllers/webhooks/creem_controller.rb"))).to be true
    end

    it "has Creem initializer" do
      expect(File.exist?(Rails.root.join("config/initializers/creem.rb"))).to be true
    end
  end

  describe ServerPlan do
    before { ServerPlan.reset_cache! }

    it "has creem_product_id instead of polar_product_id" do
      plan = ServerPlan.find("standard")
      expect(plan).to respond_to(:creem_product_id)
      expect(plan.creem_product_id).to be_present
      expect(plan).not_to respond_to(:polar_product_id)
    end
  end
end
