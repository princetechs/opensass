# frozen_string_literal: true

require "rails_helper"

RSpec.describe Containers::ConfigUpdater do
  let(:cloud_provider) { create(:cloud_provider) }
  let(:user) { create(:user, :active_subscriber) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
  let(:project) { create(:project, tenant: tenant, status: "running", created_by: user,
                          settings: { "telegram_bot_token" => "123:ABC" }) }

  before do
    user.user_api_keys.create!(provider: "anthropic_subscription", api_key: "sk-ant-oat01-testkey")
  end

  describe ".call" do
    context "with no container" do
      it "returns false" do
        expect(described_class.call(project: project)).to be false
      end
    end

    context "with a local container" do
      let(:local_node) { create(:worker_node, :ready, :local) }
      let!(:container) { create(:container, :running, project: project, worker_node: local_node, docker_id: "openclaw-test-1") }

      before do
        allow(described_class).to receive(:system).and_return(true)
        allow(File).to receive(:write)
        allow(IO).to receive(:popen).and_return(true)
      end

      it "writes config to the container" do
        described_class.call(project: project)
        expect(described_class).to have_received(:system).with(/docker cp.*openclaw\.json/).at_least(:once)
      end

      it "writes auth-profiles.json for token-based auth" do
        described_class.call(project: project)
        expect(described_class).to have_received(:system).with(/auth-profiles\.json/).at_least(:once)
      end

      it "restarts the container" do
        described_class.call(project: project)
        expect(described_class).to have_received(:system).with(/docker restart/)
      end

      it "fixes file ownership" do
        described_class.call(project: project)
        expect(described_class).to have_received(:system).with(/chown -R node:node/)
      end

      it "returns true on success" do
        expect(described_class.call(project: project)).to be true
      end
    end

    context "with a remote container" do
      let(:remote_node) { create(:worker_node, :ready, cloud_provider: cloud_provider) }
      let!(:container) { create(:container, :running, project: project, worker_node: remote_node, docker_id: "openclaw-99") }

      let(:mock_ssh) { instance_double(Net::SSH::Connection::Session) }

      before do
        allow(Net::SSH).to receive(:start).and_yield(mock_ssh)
        allow(mock_ssh).to receive(:exec!).and_return("")
      end

      it "writes config via SSH" do
        expect(mock_ssh).to receive(:exec!).with(/docker cp.*openclaw\.json/).and_return("")
        described_class.call(project: project)
      end

      it "writes auth-profiles via SSH" do
        expect(mock_ssh).to receive(:exec!).with(/auth-profiles\.json/).and_return("")
        described_class.call(project: project)
      end

      it "restarts container via SSH" do
        expect(mock_ssh).to receive(:exec!).with(/docker restart/).and_return("")
        described_class.call(project: project)
      end

      it "returns true on success" do
        expect(described_class.call(project: project)).to be true
      end
    end
  end
end
