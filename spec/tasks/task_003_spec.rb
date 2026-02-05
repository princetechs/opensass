# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 003: Tenant & Membership", type: :task do
  describe "Tenant model" do
    it "exists" do
      expect(defined?(Tenant)).to eq("constant")
    end

    describe "validations" do
      it "requires name" do
        tenant = build(:tenant, name: nil)
        expect(tenant).not_to be_valid
        expect(tenant.errors[:name]).to include("can't be blank")
      end

      it "requires subdomain" do
        tenant = build(:tenant, subdomain: nil)
        expect(tenant).not_to be_valid
      end

      it "validates subdomain format" do
        tenant = build(:tenant, subdomain: "123invalid")
        expect(tenant).not_to be_valid
      end

      it "validates subdomain uniqueness" do
        create(:tenant, subdomain: "test-org")
        tenant = build(:tenant, subdomain: "test-org")
        expect(tenant).not_to be_valid
      end

      it "validates plan inclusion" do
        tenant = build(:tenant, plan: "invalid_plan")
        expect(tenant).not_to be_valid
      end
    end

    describe "associations" do
      let(:tenant) { create(:tenant) }
      let(:user) { create(:user) }

      it "has many memberships" do
        expect(Tenant.reflect_on_association(:memberships).macro).to eq(:has_many)
      end

      it "has many users through memberships" do
        expect(Tenant.reflect_on_association(:users).macro).to eq(:has_many)
      end
    end

    describe "scopes" do
      it "returns active tenants" do
        active = create(:tenant, active: true)
        inactive = create(:tenant, :inactive)
        expect(Tenant.active).to include(active)
        expect(Tenant.active).not_to include(inactive)
      end
    end

    describe "instance methods" do
      let(:tenant) { create(:tenant, :trial) }

      it "#trial_active? returns true when trial is active" do
        expect(tenant.trial_active?).to be true
      end

      it "#trial_expired? returns false when trial is active" do
        expect(tenant.trial_expired?).to be false
      end

      it "#trial_expired? returns true when trial is expired" do
        expired_tenant = create(:tenant, :trial_expired)
        expect(expired_tenant.trial_expired?).to be true
      end
    end
  end

  describe "Membership model" do
    it "exists" do
      expect(defined?(Membership)).to eq("constant")
    end

    describe "validations" do
      it "requires role" do
        membership = build(:membership, role: nil)
        expect(membership).not_to be_valid
      end

      it "validates role inclusion" do
        membership = build(:membership, role: "superadmin")
        expect(membership).not_to be_valid
      end

      it "prevents duplicate user-tenant pairs" do
        user = create(:user)
        tenant = create(:tenant)
        create(:membership, user: user, tenant: tenant)
        duplicate = build(:membership, user: user, tenant: tenant)
        expect(duplicate).not_to be_valid
      end
    end

    describe "scopes" do
      let(:user) { create(:user) }
      let(:tenant) { create(:tenant) }

      it "returns accepted memberships" do
        accepted = create(:membership, user: user, tenant: tenant)
        pending = create(:membership, :pending)
        expect(Membership.accepted).to include(accepted)
        expect(Membership.accepted).not_to include(pending)
      end

      it "returns pending memberships" do
        pending = create(:membership, :pending)
        expect(Membership.pending).to include(pending)
      end

      it "returns owner memberships" do
        owner = create(:membership, :owner)
        member = create(:membership)
        expect(Membership.owners).to include(owner)
        expect(Membership.owners).not_to include(member)
      end
    end

    describe "instance methods" do
      let(:membership) { create(:membership) }

      it "#accepted? returns true when accepted" do
        expect(membership.accepted?).to be true
      end

      it "#pending? returns true when pending" do
        pending = create(:membership, :pending)
        expect(pending.pending?).to be true
      end

      it "#owner? returns true for owner role" do
        owner = create(:membership, :owner)
        expect(owner.owner?).to be true
        expect(membership.owner?).to be false
      end

      it "#admin? returns true for admin/owner roles" do
        owner = create(:membership, :owner)
        admin = create(:membership, :admin)
        expect(owner.admin?).to be true
        expect(admin.admin?).to be true
        expect(membership.admin?).to be false
      end

      it "#accept! updates accepted_at" do
        pending = create(:membership, :pending)
        pending.accept!
        expect(pending.accepted?).to be true
      end
    end
  end

  describe "User tenant methods" do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }

    before do
      create(:membership, user: user, tenant: tenant, role: "owner")
    end

    it "#member_of? returns true for member tenant" do
      expect(user.member_of?(tenant)).to be true
    end

    it "#member_of? returns false for non-member tenant" do
      other_tenant = create(:tenant)
      expect(user.member_of?(other_tenant)).to be false
    end

    it "#role_in returns the user's role" do
      expect(user.role_in(tenant)).to eq("owner")
    end

    it "#owner_of? returns true for owner" do
      expect(user.owner_of?(tenant)).to be true
    end

    it "#admin_of? returns true for admin/owner" do
      expect(user.admin_of?(tenant)).to be true
    end

    it "#current_tenant returns first tenant" do
      expect(user.current_tenant).to eq(tenant)
    end

    it "#active_tenants returns active tenants" do
      expect(user.active_tenants).to include(tenant)
    end
  end

  describe "Factories" do
    it "creates valid tenant" do
      expect(build(:tenant)).to be_valid
    end

    it "creates valid membership" do
      expect(build(:membership)).to be_valid
    end

    it "creates tenant with trial trait" do
      tenant = create(:tenant, :trial)
      expect(tenant.trial_ends_at).to be > Time.current
    end

    it "creates membership with owner trait" do
      membership = create(:membership, :owner)
      expect(membership.role).to eq("owner")
    end
  end
end
