# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 020: Production Config", type: :task do
  describe "Dockerfile" do
    let(:dockerfile) { File.read(Rails.root.join("Dockerfile")) }

    it "uses Ruby base image" do
      expect(dockerfile).to include("FROM registry.docker.com/library/ruby")
    end

    it "sets Rails environment" do
      expect(dockerfile).to include('ENV RAILS_ENV="production"')
    end

    it "exposes port 3000" do
      expect(dockerfile).to include("EXPOSE 3000")
    end
  end

  describe "Kamal Config" do
    let(:config) { YAML.load_file(Rails.root.join("config/deploy.yml")) }

    it "has service name" do
      expect(config["service"]).to eq("opensass")
    end

    it "has image name" do
      expect(config["image"]).to be_present
    end

    it "has servers configured" do
      expect(config["servers"]).to be_present
    end

    it "has proxy ssl enabled" do
      expect(config["proxy"]["ssl"]).to be true
    end
  end
end
