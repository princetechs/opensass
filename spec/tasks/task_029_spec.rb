# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 029: Cloud Storage" do
  describe "storage.yml" do
    let(:storage_path) { Rails.root.join("config", "storage.yml") }
    let(:storage_content) { File.read(storage_path) }

    it "exists" do
      expect(File.exist?(storage_path)).to be true
    end

    it "defines local storage" do
      expect(storage_content).to include("local:")
    end

    it "defines test storage" do
      expect(storage_content).to include("test:")
    end

    it "defines amazon S3 storage" do
      expect(storage_content).to include("amazon:")
    end

    it "uses environment variables for S3 credentials" do
      expect(storage_content).to include('ENV["AWS_ACCESS_KEY_ID"]')
      expect(storage_content).to include('ENV["AWS_SECRET_ACCESS_KEY"]')
    end

    it "uses environment variable for S3 bucket" do
      expect(storage_content).to include('ENV["AWS_S3_BUCKET"]')
    end

    it "uses environment variable for AWS region" do
      expect(storage_content).to include('ENV.fetch("AWS_REGION"')
    end
  end

  describe "production environment" do
    it "uses amazon storage service" do
      # Read production.rb and check for amazon storage
      production_config = File.read(Rails.root.join("config", "environments", "production.rb"))
      expect(production_config).to include("config.active_storage.service = :amazon")
    end
  end

  describe "Gemfile" do
    let(:gemfile_content) { File.read(Rails.root.join("Gemfile")) }

    it "includes aws-sdk-s3 gem" do
      expect(gemfile_content).to include('gem "aws-sdk-s3"')
    end
  end
end
