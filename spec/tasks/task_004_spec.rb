# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 004: Project & Container", type: :task do
  describe "Project model" do
    it "exists" do
      expect(defined?(Project)).to eq("constant")
    end

    describe "validations" do
      it "requires name" do
        project = build(:project, name: nil)
        expect(project).not_to be_valid
      end

      it "validates name uniqueness within tenant" do
        tenant = create(:tenant)
        user = create(:user)
        create(:project, tenant: tenant, created_by: user, name: "Test")
        duplicate = build(:project, tenant: tenant, created_by: user, name: "Test")
        expect(duplicate).not_to be_valid
      end

      it "allows same name in different tenants" do
        user = create(:user)
        project1 = create(:project, name: "Test", created_by: user)
        project2 = build(:project, name: "Test", created_by: user)
        expect(project2).to be_valid
      end
    end

    describe "associations" do
      it "belongs to tenant" do
        expect(Project.reflect_on_association(:tenant).macro).to eq(:belongs_to)
      end

      it "belongs to created_by" do
        expect(Project.reflect_on_association(:created_by).macro).to eq(:belongs_to)
      end

      it "has one container" do
        expect(Project.reflect_on_association(:container).macro).to eq(:has_one)
      end
    end

    describe "AASM state machine" do
      let(:project) { create(:project, status: "pending") }

      it "starts in pending state" do
        expect(project.pending?).to be true
      end

      it "transitions from pending to provisioning" do
        expect(project.may_provision?).to be true
        project.provision!
        expect(project.provisioning?).to be true
      end

      it "transitions from provisioning to running" do
        project.provision!
        expect(project.may_start?).to be true
        project.start!
        expect(project.running?).to be true
      end

      it "transitions from running to stopped" do
        project.update!(status: "running")
        expect(project.may_stop?).to be true
        project.stop!
        expect(project.stopped?).to be true
      end

      it "transitions to error state" do
        expect(project.may_fail?).to be true
        project.fail!
        expect(project.error?).to be true
      end

      it "recovers from error" do
        project.fail!
        expect(project.may_recover?).to be true
        project.recover!
        expect(project.pending?).to be true
      end
    end

    describe "gateway_token" do
      it "generates gateway_token on create" do
        project = create(:project)
        expect(project.gateway_token).to be_present
        expect(project.gateway_token.length).to eq(64)
      end
    end

    describe "#webchat_url" do
      it "returns nil without container" do
        project = create(:project)
        expect(project.webchat_url).to be_nil
      end

      it "returns URL with container" do
        project = create(:project, :with_container)
        expect(project.webchat_url).to include("localhost")
      end
    end
  end

  describe "Container model" do
    it "exists" do
      expect(defined?(Container)).to eq("constant")
    end

    describe "validations" do
      it "validates docker_id uniqueness" do
        create(:container, docker_id: "abc123")
        duplicate = build(:container, docker_id: "abc123")
        expect(duplicate).not_to be_valid
      end

      it "validates host_port uniqueness" do
        create(:container, host_port: 19001)
        duplicate = build(:container, host_port: 19001)
        expect(duplicate).not_to be_valid
      end
    end

    describe "AASM state machine" do
      let(:container) { create(:container, status: "created") }

      it "starts in created state" do
        expect(container.created?).to be true
      end

      it "transitions to running" do
        container.start!
        expect(container.running?).to be true
        expect(container.started_at).to be_present
      end

      it "transitions to stopped" do
        container.start!
        container.stop!
        expect(container.stopped?).to be true
        expect(container.stopped_at).to be_present
      end

      it "transitions to error" do
        container.fail!
        expect(container.error?).to be true
      end

      it "transitions to removed" do
        container.remove!
        expect(container.removed?).to be true
      end
    end

    describe "scopes" do
      it "returns running containers" do
        running = create(:container, :running)
        stopped = create(:container, :stopped)
        expect(Container.running).to include(running)
        expect(Container.running).not_to include(stopped)
      end

      it "returns removable containers" do
        old = create(:container, :old_stopped)
        recent = create(:container, :stopped)
        expect(Container.removable).to include(old)
        expect(Container.removable).not_to include(recent)
      end
    end

    describe "#uptime" do
      it "returns nil when not running" do
        container = create(:container, :stopped)
        expect(container.uptime).to be_nil
      end

      it "returns uptime in seconds when running" do
        container = create(:container, :running)
        expect(container.uptime).to be > 0
      end
    end

    describe "#uptime_formatted" do
      it "returns N/A when not running" do
        container = create(:container, :stopped)
        expect(container.uptime_formatted).to eq("N/A")
      end

      it "returns formatted uptime" do
        container = create(:container, status: "running", started_at: 2.hours.ago)
        expect(container.uptime_formatted).to include("h")
      end
    end

    describe "#healthy?" do
      it "returns true when healthy" do
        container = create(:container, :healthy)
        expect(container.healthy?).to be true
      end

      it "returns false when unhealthy" do
        container = create(:container, :unhealthy)
        expect(container.healthy?).to be false
      end
    end

    describe "#update_health" do
      it "updates health status and timestamp" do
        container = create(:container)
        container.update_health("healthy")
        expect(container.health_status).to eq("healthy")
        expect(container.last_health_check).to be_present
      end
    end
  end

  describe "Factories" do
    it "creates valid project" do
      expect(build(:project)).to be_valid
    end

    it "creates valid container" do
      expect(build(:container)).to be_valid
    end

    it "creates project with container trait" do
      project = create(:project, :with_container)
      expect(project.container).to be_present
    end

    it "creates running container" do
      container = create(:container, :running)
      expect(container.running?).to be true
    end
  end
end
