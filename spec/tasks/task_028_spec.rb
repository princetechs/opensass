# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 028: Docker Healthcheck" do
  describe "Dockerfile" do
    let(:dockerfile_path) { Rails.root.join("Dockerfile") }
    let(:dockerfile_content) { File.read(dockerfile_path) }

    it "exists" do
      expect(File.exist?(dockerfile_path)).to be true
    end

    it "has HEALTHCHECK instruction" do
      expect(dockerfile_content).to include("HEALTHCHECK")
    end

    it "uses curl for health check" do
      expect(dockerfile_content).to match(/HEALTHCHECK.*curl.*\/up/m)
    end

    it "has curl installed in runtime stage" do
      expect(dockerfile_content).to match(/apt-get install.*curl/)
    end

    it "configures health check interval" do
      expect(dockerfile_content).to match(/--interval=\d+s/)
    end

    it "configures health check timeout" do
      expect(dockerfile_content).to match(/--timeout=\d+s/)
    end

    it "configures health check retries" do
      expect(dockerfile_content).to match(/--retries=\d+/)
    end
  end

  describe "docker-compose.production.yml" do
    let(:compose_path) { Rails.root.join("docker-compose.production.yml") }
    let(:compose_content) { File.read(compose_path) }

    it "exists" do
      expect(File.exist?(compose_path)).to be true
    end

    it "defines app service" do
      expect(compose_content).to include("app:")
    end

    it "defines db service" do
      expect(compose_content).to include("db:")
    end

    it "has healthcheck for app service" do
      expect(compose_content).to match(/healthcheck:.*test:.*curl/m)
    end

    it "has healthcheck for db service" do
      expect(compose_content).to match(/healthcheck:.*pg_isready/m)
    end

    it "configures restart policy" do
      expect(compose_content).to include("restart: unless-stopped")
    end

    it "uses postgres:16 image" do
      expect(compose_content).to match(/postgres:16/)
    end
  end
end
