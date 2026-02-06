# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 016: Background Jobs", type: :task do
  let(:client) { mock_docker_client }

  before do
    stub_container_lifecycle(client)
    stub_container_status(client)
  end

  describe "ContainerRestartJob" do
    it "exists" do
      expect(defined?(ContainerRestartJob)).to eq("constant")
    end

    it "restarts running container" do
      container = create(:container, :running)
      
      ContainerRestartJob.perform_now(container.id)
      
      expect(container.reload.running?).to be true
    end

    it "does not restart stopped container" do
      container = create(:container, :stopped)
      
      ContainerRestartJob.perform_now(container.id)
      
      expect(container.reload.stopped?).to be true
    end
  end

  describe "HealthCheckSchedulerJob" do
    it "exists" do
      expect(defined?(HealthCheckSchedulerJob)).to eq("constant")
    end

    it "enqueues health check for running containers" do
      create(:container, :running)
      create(:container, :running)
      create(:container, :stopped)

      expect {
        HealthCheckSchedulerJob.perform_now
      }.to have_enqueued_job(ContainerHealthJob).exactly(2).times
    end
  end

  describe "ApiTokenCleanupJob" do
    it "exists" do
      expect(defined?(ApiTokenCleanupJob)).to eq("constant")
    end

    it "cleans up old expired tokens" do
      old_expired = create(:api_token, expires_at: 31.days.ago)
      recent_expired = create(:api_token, expires_at: 1.day.ago)
      active = create(:api_token)

      ApiTokenCleanupJob.perform_now

      expect(ApiToken.exists?(old_expired.id)).to be false
      expect(ApiToken.exists?(recent_expired.id)).to be true
      expect(ApiToken.exists?(active.id)).to be true
    end

    it "cleans up old revoked tokens" do
      old_revoked = create(:api_token, revoked_at: 91.days.ago)
      recent_revoked = create(:api_token, revoked_at: 1.day.ago)

      ApiTokenCleanupJob.perform_now

      expect(ApiToken.exists?(old_revoked.id)).to be false
      expect(ApiToken.exists?(recent_revoked.id)).to be true
    end
  end

  describe "Recurring Configuration" do
    it "has valid YAML syntax" do
      config = YAML.load_file(Rails.root.join("config/recurring.yml"))
      expect(config["production"]).to be_present
    end

    it "defines required jobs" do
      config = YAML.load_file(Rails.root.join("config/recurring.yml"))
      jobs = config["production"].keys
      
      expect(jobs).to include("container_health_check_scheduler")
      expect(jobs).to include("container_cleanup")
      expect(jobs).to include("api_token_cleanup")
    end
  end
end
