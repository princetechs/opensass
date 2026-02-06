# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 017: Tenant Scoping", type: :task do
  describe "Current Attributes" do
    it "exists" do
      expect(defined?(Current)).to eq("constant")
    end

    it "sets tenant when user is set" do
      user = create(:user)
      tenant = create(:tenant)
      create(:membership, user: user, tenant: tenant, role: "owner")
      
      Current.user = user
      expect(Current.tenant).to eq(tenant)
    end

    it "clears attributes on reset" do
      Current.user = create(:user)
      Current.reset
      expect(Current.user).to be_nil
    end
  end

  describe "TenantScoped Concern", type: :controller do
    controller(ApplicationController) do
      include TenantScoped
      
      def index
        render json: { 
          user_id: Current.user&.id,
          tenant_id: Current.tenant&.id 
        }
      end
    end

    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }

    before do
      create(:membership, user: user, tenant: tenant, role: "owner")
      sign_in user
      allow(controller).to receive(:current_user).and_return(user)
      allow(controller).to receive(:user_signed_in?).and_return(true)
    end

    it "sets Current.user" do
      get :index
      json = JSON.parse(response.body)
      expect(json["user_id"]).to eq(user.id)
    end

    it "sets Current.tenant" do
      get :index
      json = JSON.parse(response.body)
      expect(json["tenant_id"]).to eq(tenant.id)
    end
  end
end
