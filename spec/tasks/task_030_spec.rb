# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 030: Observability" do
  describe "Sentry configuration" do
    let(:sentry_initializer) { Rails.root.join("config", "initializers", "sentry.rb") }
    let(:sentry_content) { File.read(sentry_initializer) }

    it "has sentry initializer" do
      expect(File.exist?(sentry_initializer)).to be true
    end

    it "initializes Sentry" do
      expect(sentry_content).to include("Sentry.init")
    end

    it "uses environment variable for DSN" do
      expect(sentry_content).to include('ENV["SENTRY_DSN"]')
    end

    it "configures breadcrumbs logger" do
      expect(sentry_content).to include("breadcrumbs_logger")
    end

    it "configures traces sample rate" do
      expect(sentry_content).to include("traces_sample_rate")
    end

    it "only enables in production/staging" do
      expect(sentry_content).to include("enabled_environments")
      expect(sentry_content).to match(/production.*staging|staging.*production/)
    end

    it "filters sensitive data" do
      expect(sentry_content).to include("before_send")
      expect(sentry_content).to include("password")
    end
  end

  describe "Lograge configuration" do
    let(:lograge_initializer) { Rails.root.join("config", "initializers", "lograge.rb") }
    let(:lograge_content) { File.read(lograge_initializer) }

    it "has lograge initializer" do
      expect(File.exist?(lograge_initializer)).to be true
    end

    it "enables lograge" do
      expect(lograge_content).to include("config.lograge.enabled = true")
    end

    it "uses JSON formatter" do
      expect(lograge_content).to include("Lograge::Formatters::Json.new")
    end

    it "includes custom options" do
      expect(lograge_content).to include("custom_options")
    end

    it "includes user_id in logs" do
      expect(lograge_content).to include("user_id")
    end

    it "includes tenant_id in logs" do
      expect(lograge_content).to include("tenant_id")
    end

    it "includes request_id in logs" do
      expect(lograge_content).to include("request_id")
    end
  end

  describe "Gemfile" do
    let(:gemfile_content) { File.read(Rails.root.join("Gemfile")) }

    it "includes sentry-ruby gem" do
      expect(gemfile_content).to include('gem "sentry-ruby"')
    end

    it "includes sentry-rails gem" do
      expect(gemfile_content).to include('gem "sentry-rails"')
    end

    it "includes lograge gem" do
      expect(gemfile_content).to include('gem "lograge"')
    end
  end
end
