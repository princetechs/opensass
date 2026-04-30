# frozen_string_literal: true

require "json"
require "fileutils"
require "securerandom"
require "time"

module StackOrchestrator
  class WorkerStore
    DEFAULT_PATH = File.expand_path("../storage/workers.json", __dir__)

    def initialize(path: ENV.fetch("WORKER_STORE_PATH", DEFAULT_PATH))
      @path = path
      ensure_store!
    end

    def all
      JSON.parse(File.read(@path))
    end

    def ready
      all.select { |item| item["status"] == "ready" }
    end

    def create(attrs)
      record = {
        "workerId" => SecureRandom.uuid,
        "status" => "provisioning",
        "allocatedMemoryMb" => 0,
        "allocatedCpus" => 0.0,
        "containerCount" => 0,
        "createdAt" => Time.now.utc.iso8601,
        "updatedAt" => Time.now.utc.iso8601
      }.merge(attrs)

      mutate do |data|
        data << record
        record
      end
    end

    def update(worker_id)
      mutate do |data|
        record = data.find { |item| item["workerId"] == worker_id }
        return nil unless record

        yield record if block_given?
        record["updatedAt"] = Time.now.utc.iso8601
        record
      end
    end

    def find(worker_id)
      all.find { |item| item["workerId"] == worker_id }
    end

    def allocate!(worker_id, memory_mb:, cpus:)
      update(worker_id) do |record|
        record["allocatedMemoryMb"] = record.fetch("allocatedMemoryMb", 0).to_i + memory_mb.to_i
        record["allocatedCpus"] = record.fetch("allocatedCpus", 0.0).to_f + cpus.to_f
        record["containerCount"] = record.fetch("containerCount", 0).to_i + 1
      end
    end

    private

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
  end
end
