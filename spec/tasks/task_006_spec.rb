# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 006: API Token", type: :task do
  describe "ApiToken model" do
    it "exists" do
      expect(defined?(ApiToken)).to eq("constant")
    end

    describe "validations" do
      it "requires name" do
        token = build(:api_token, name: nil)
        expect(token).not_to be_valid
      end

      it "requires token_digest" do
        token = build(:api_token, token_digest: nil)
        expect(token).not_to be_valid
      end

      it "requires unique token_digest" do
        digest = Digest::SHA256.hexdigest("test")
        create(:api_token, token_digest: digest)
        duplicate = build(:api_token, token_digest: digest)
        expect(duplicate).not_to be_valid
      end
    end

    describe ".generate" do
      let(:user) { create(:user) }
      let(:tenant) { create(:tenant) }

      it "creates token and returns both record and plain token" do
        api_token, token = ApiToken.generate(user: user, tenant: tenant, name: "Test")
        expect(api_token).to be_persisted
        expect(token).to be_present
        expect(token.length).to eq(64)
      end

      it "stores digest, not plain token" do
        api_token, token = ApiToken.generate(user: user, tenant: tenant, name: "Test")
        expect(api_token.token_digest).not_to eq(token)
        expect(api_token.token_digest).to eq(Digest::SHA256.hexdigest(token))
      end

      it "sets expiration when provided" do
        api_token, _ = ApiToken.generate(user: user, tenant: tenant, name: "Test", expires_in: 30.days)
        expect(api_token.expires_at).to be_within(1.minute).of(30.days.from_now)
      end
    end

    describe ".find_by_token" do
      let(:user) { create(:user) }
      let(:tenant) { create(:tenant) }

      it "finds token by plain text token" do
        api_token, token = ApiToken.generate(user: user, tenant: tenant, name: "Test")
        found = ApiToken.find_by_token(token)
        expect(found).to eq(api_token)
      end

      it "returns nil for invalid token" do
        found = ApiToken.find_by_token("invalid")
        expect(found).to be_nil
      end

      it "returns nil for blank token" do
        found = ApiToken.find_by_token("")
        expect(found).to be_nil
      end
    end

    describe "scopes" do
      let(:user) { create(:user) }
      let(:tenant) { create(:tenant) }

      it "returns active tokens" do
        active = create(:api_token, user: user, tenant: tenant)
        expired = create(:api_token, :expired, user: user, tenant: tenant)
        revoked = create(:api_token, :revoked, user: user, tenant: tenant)

        expect(ApiToken.active).to include(active)
        expect(ApiToken.active).not_to include(expired)
        expect(ApiToken.active).not_to include(revoked)
      end

      it "returns expired tokens" do
        expired = create(:api_token, :expired, user: user, tenant: tenant)
        active = create(:api_token, user: user, tenant: tenant)

        expect(ApiToken.expired).to include(expired)
        expect(ApiToken.expired).not_to include(active)
      end

      it "returns revoked tokens" do
        revoked = create(:api_token, :revoked, user: user, tenant: tenant)
        active = create(:api_token, user: user, tenant: tenant)

        expect(ApiToken.revoked).to include(revoked)
        expect(ApiToken.revoked).not_to include(active)
      end
    end

    describe "#valid_for_use?" do
      let(:user) { create(:user) }
      let(:tenant) { create(:tenant) }

      it "returns true for active token" do
        token = create(:api_token, user: user, tenant: tenant)
        expect(token.valid_for_use?).to be true
      end

      it "returns false for expired token" do
        token = create(:api_token, :expired, user: user, tenant: tenant)
        expect(token.valid_for_use?).to be false
      end

      it "returns false for revoked token" do
        token = create(:api_token, :revoked, user: user, tenant: tenant)
        expect(token.valid_for_use?).to be false
      end
    end

    describe "#revoke!" do
      it "sets revoked_at timestamp" do
        token = create(:api_token)
        token.revoke!
        expect(token.revoked?).to be true
        expect(token.revoked_at).to be_present
      end
    end

    describe "#touch_last_used!" do
      it "updates last_used_at" do
        token = create(:api_token)
        expect(token.last_used_at).to be_nil
        token.touch_last_used!
        expect(token.last_used_at).to be_present
      end
    end
  end

  describe "Factories" do
    it "creates valid api_token" do
      expect(build(:api_token)).to be_valid
    end

    it "creates expired token" do
      token = create(:api_token, :expired)
      expect(token.expired?).to be true
    end

    it "creates revoked token" do
      token = create(:api_token, :revoked)
      expect(token.revoked?).to be true
    end
  end
end
