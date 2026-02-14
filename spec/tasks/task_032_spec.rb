# frozen_string_literal: true

require 'rails_helper'

RSpec.describe SubscriptionsController, type: :controller do
  let(:user) { create(:user, :active_subscriber) }

  before do
    # Manually set current_user to bypass sign_in helper
    allow(controller).to receive(:current_user).and_return(user)
    allow(controller).to receive(:authenticate_user!).and_return(true)
    allow_any_instance_of(Dodo::Client).to receive(:cancel_subscription).and_return(true)
  end

  describe "DELETE #cancel" do
    context "with active subscription" do
      it "cancels the subscription" do
        delete :cancel
        user.reload
        expect(user.subscription_status).to eq("cancelled")
      end

      it "redirects to dashboard with notice" do
        delete :cancel
        expect(response).to redirect_to(dashboard_path)
        expect(flash[:notice]).to include("cancelled")
      end

      it "calls Dodo API to cancel subscription" do
        expect_any_instance_of(Dodo::Client).to receive(:cancel_subscription).with(user.payment_customer_id)
        delete :cancel
      end
    end

    context "without active subscription" do
      let(:user) { create(:user, subscription_status: "unverified") }

      it "redirects with alert" do
        delete :cancel
        expect(response).to redirect_to(dashboard_path)
        expect(flash[:alert]).to include("No active subscription to cancel")
      end

      it "does not change subscription status" do
        expect {
          delete :cancel
        }.not_to change { user.reload.subscription_status }
      end
    end

    context "user without payment_customer_id" do
      let(:user) { create(:user, subscription_status: "active", payment_customer_id: nil) }

      it "does not call Dodo API" do
        expect_any_instance_of(Dodo::Client).not_to receive(:cancel_subscription)
        delete :cancel
      end

      it "still cancels the subscription locally" do
        delete :cancel
        user.reload
        expect(user.subscription_status).to eq("cancelled")
      end
    end
  end
end