# frozen_string_literal: true

require "json"
require "fileutils"
require "securerandom"
require "time"

module StackOrchestrator
  class DeploymentStore
    DEFAULT_PATH = File.expand_path("../storage/deployments.json", __dir__)

    def initialize(path: ENV.fetch("DEPLOYMENT_STORE_PATH", DEFAULT_PATH))
      @path = path
      ensure_store!
    end

    def create(payload)
      record = {
        "deploymentId" => SecureRandom.uuid,
        "externalRef" => payload.fetch("externalRef"),
        "stackSlug" => payload.dig("stack", "slug"),
        "stackVersion" => payload.dig("stack", "version"),
        "status" => "running",
        "plan" => payload["plan"] || {},
        "placement" => payload["placement"] || {},
        "config" => payload["config"] || {},
        "secrets" => payload["secrets"] || {},
        "capabilities" => payload["capabilities"] || {},
        "runtimeMetadata" => {
          "stub" => true,
          "createdBy" => "stack-orchestrator",
          "createdAt" => Time.now.utc.iso8601
        },
        "endpoints" => default_endpoints(payload),
        "logs" => ["[#{Time.now.utc.iso8601}] deployment created for #{payload.fetch("externalRef")}"],
        "createdAt" => Time.now.utc.iso8601,
        "updatedAt" => Time.now.utc.iso8601
      }

      mutate do |data|
        existing = data.find { |item| item["externalRef"] == record["externalRef"] }
        return existing if existing

        data << record
        record
      end
    end

    def fetch(deployment_id)
      all.find { |item| item["deploymentId"] == deployment_id }
    end

    def fetch_by_external_ref(external_ref)
      all.find { |item| item["externalRef"] == external_ref }
    end

    def update(deployment_id)
      mutate do |data|
        record = data.find { |item| item["deploymentId"] == deployment_id }
        return nil unless record

        yield record if block_given?
        record["updatedAt"] = Time.now.utc.iso8601
        record
      end
    end

    def destroy(deployment_id)
      mutate do |data|
        record = data.find { |item| item["deploymentId"] == deployment_id }
        return nil unless record

        record["status"] = "destroyed"
        append_log(record, "deployment destroyed")
        record["updatedAt"] = Time.now.utc.iso8601
        record
      end
    end

    def append_log(record, message)
      record["logs"] ||= []
      record["logs"] << "[#{Time.now.utc.iso8601}] #{message}"
      record["logs"] = record["logs"].last(200)
    end

    private

    def all
      JSON.parse(File.read(@path))
    end

    def mutate
      data = all
      result = yield(data)
      File.write(@path, JSON.pretty_generate(data))
      result
    end

    def ensure_store!
      FileUtils.mkdir_p(File.dirname(@path))
      File.write(@path, "[]") unless File.exist?(@path)
    end

    def default_endpoints(payload)
      slug = payload.fetch("externalRef")
      {
        "web" => "https://stub-#{slug}.example.internal",
        "api" => "https://stub-#{slug}.example.internal/api"
      }
    end
  end
end
