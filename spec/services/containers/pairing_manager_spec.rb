# frozen_string_literal: true

require "rails_helper"

RSpec.describe Containers::PairingManager do
  let(:cloud_provider) { create(:cloud_provider) }
  let(:worker_node) { create(:worker_node, :ready, cloud_provider: cloud_provider) }
  let(:project) { create(:project, status: "running") }
  let(:container) { create(:container, :running, project: project, worker_node: worker_node) }

  subject(:manager) { described_class.new(container) }

  # Mock docker exec calls
  before do
    allow_any_instance_of(described_class).to receive(:read_file_local).and_return(nil)
    allow_any_instance_of(described_class).to receive(:write_file_local).and_return(true)
  end

  describe "#list_pending" do
    it "returns empty array when no pairing file exists" do
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-pairing.json").and_return(nil)
      expect(manager.list_pending).to eq([])
    end

    it "parses OpenClaw format with 'requests' key and 'id' field" do
      pairing_json = {
        "version" => 1,
        "requests" => [
          {
            "id" => "1015995792",
            "code" => "ABC123",
            "createdAt" => "2026-02-14T21:25:02.944Z",
            "meta" => {
              "username" => "chikulara",
              "firstName" => "princechiku"
            }
          }
        ]
      }.to_json

      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-pairing.json").and_return(pairing_json)

      result = manager.list_pending
      expect(result.length).to eq(1)
      expect(result.first["senderId"]).to eq("1015995792")
      expect(result.first["displayName"]).to eq("princechiku")
      expect(result.first["username"]).to eq("chikulara")
      expect(result.first["code"]).to eq("ABC123")
      expect(result.first["timestamp"]).to eq("2026-02-14T21:25:02.944Z")
    end

    it "handles legacy format with 'pending' key and 'senderId' field" do
      pairing_json = {
        "pending" => [
          { "senderId" => "12345", "displayName" => "Test User" }
        ]
      }.to_json

      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-pairing.json").and_return(pairing_json)

      result = manager.list_pending
      expect(result.length).to eq(1)
      expect(result.first["senderId"]).to eq("12345")
    end

    it "handles malformed JSON gracefully" do
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-pairing.json").and_return("not json")
      expect(manager.list_pending).to eq([])
    end

    it "normalizes multiple pending requests" do
      pairing_json = {
        "version" => 1,
        "requests" => [
          { "id" => "111", "meta" => { "firstName" => "Alice", "username" => "alice" } },
          { "id" => "222", "meta" => { "firstName" => "Bob" } },
          { "id" => "333", "meta" => { "username" => "charlie" } }
        ]
      }.to_json

      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-pairing.json").and_return(pairing_json)

      result = manager.list_pending
      expect(result.length).to eq(3)
      expect(result[0]["displayName"]).to eq("Alice")
      expect(result[1]["displayName"]).to eq("Bob")
      expect(result[2]["displayName"]).to eq("charlie")  # falls back to username
    end
  end

  describe "#list_approved" do
    it "returns empty array when no allowFrom file exists" do
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-allowFrom.json").and_return(nil)
      expect(manager.list_approved).to eq([])
    end

    it "filters out wildcard entries" do
      allow_json = { "version" => 1, "allowFrom" => ["*", "1015995792", "9876543"] }.to_json
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-allowFrom.json").and_return(allow_json)

      result = manager.list_approved
      expect(result).to eq(["1015995792", "9876543"])
      expect(result).not_to include("*")
    end

    it "returns empty when only wildcard is present" do
      allow_json = { "version" => 1, "allowFrom" => ["*"] }.to_json
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-allowFrom.json").and_return(allow_json)

      expect(manager.list_approved).to eq([])
    end
  end

  describe "#approve" do
    before do
      allow_json = { "version" => 1, "allowFrom" => ["*"] }.to_json
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-allowFrom.json").and_return(allow_json)
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-pairing.json").and_return(nil)
      allow_any_instance_of(described_class).to receive(:write_file).and_return(true)
    end

    it "adds sender to allowFrom list" do
      expect_any_instance_of(described_class).to receive(:write_file).with(
        "telegram-allowFrom.json",
        a_string_including("1015995792")
      )

      expect(manager.approve("1015995792")).to be true
    end

    it "does not duplicate existing sender" do
      allow_json = { "version" => 1, "allowFrom" => ["*", "1015995792"] }.to_json
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-allowFrom.json").and_return(allow_json)

      expect(manager.approve("1015995792")).to be true
    end

    it "removes sender from pending requests" do
      pairing_json = {
        "version" => 1,
        "requests" => [
          { "id" => "1015995792", "code" => "ABC" },
          { "id" => "9999", "code" => "DEF" }
        ]
      }.to_json

      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-pairing.json").and_return(pairing_json)

      written_pairing = nil
      allow_any_instance_of(described_class).to receive(:write_file) do |_instance, filename, content|
        written_pairing = content if filename == "telegram-pairing.json"
        true
      end

      manager.approve("1015995792")

      if written_pairing
        parsed = JSON.parse(written_pairing)
        ids = (parsed["requests"] || []).map { |r| r["id"] }
        expect(ids).not_to include("1015995792")
        expect(ids).to include("9999")
      end
    end
  end

  describe "#revoke" do
    it "removes sender from allowFrom list" do
      allow_json = { "version" => 1, "allowFrom" => ["*", "1015995792", "9999"] }.to_json
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-allowFrom.json").and_return(allow_json)

      written_content = nil
      allow_any_instance_of(described_class).to receive(:write_file) do |_instance, filename, content|
        written_content = content if filename == "telegram-allowFrom.json"
        true
      end

      expect(manager.revoke("1015995792")).to be true

      if written_content
        parsed = JSON.parse(written_content)
        expect(parsed["allowFrom"]).to include("*")
        expect(parsed["allowFrom"]).not_to include("1015995792")
        expect(parsed["allowFrom"]).to include("9999")
      end
    end

    it "returns false when no allowFrom file exists" do
      allow_any_instance_of(described_class).to receive(:read_file).with("telegram-allowFrom.json").and_return(nil)
      expect(manager.revoke("12345")).to be false
    end
  end
end
