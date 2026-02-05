# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 001: Project Setup", type: :task do
  describe "Gems installation" do
    it "has devise gem loaded" do
      expect(defined?(Devise)).to be_truthy
    end

    it "has docker-api gem loaded" do
      expect(defined?(Docker)).to be_truthy
    end

    it "has rspec-rails gem loaded" do
      expect(defined?(RSpec::Rails)).to be_truthy
    end

    it "has factory_bot_rails gem loaded" do
      expect(defined?(FactoryBot)).to be_truthy
    end

    it "has pagy gem loaded" do
      expect(defined?(Pagy)).to be_truthy
    end

    it "has aasm gem loaded" do
      expect(defined?(AASM)).to be_truthy
    end
  end

  describe "BaseService class" do
    it "exists and is defined" do
      expect(defined?(BaseService)).to eq("constant")
    end

    it "responds to .call class method" do
      expect(BaseService).to respond_to(:call)
    end

    it "raises NotImplementedError for #perform" do
      expect { BaseService.call }.to raise_error(NotImplementedError)
    end
  end

  describe "ServiceResult class" do
    it "exists and is defined" do
      expect(defined?(ServiceResult)).to eq("constant")
    end

    it "can create a success result" do
      result = ServiceResult.new(success: true, data: { foo: "bar" }, errors: [])
      expect(result.success?).to be true
      expect(result.data).to eq({ foo: "bar" })
    end

    it "can create a failure result" do
      result = ServiceResult.new(success: false, data: nil, errors: ["Something went wrong"])
      expect(result.failure?).to be true
      expect(result.errors).to include("Something went wrong")
    end

    it "supports on_success callback" do
      result = ServiceResult.new(success: true, data: "test", errors: [])
      received = nil
      result.on_success { |data| received = data }
      expect(received).to eq("test")
    end

    it "supports on_failure callback" do
      result = ServiceResult.new(success: false, data: nil, errors: ["error"])
      received = nil
      result.on_failure { |errors| received = errors }
      expect(received).to eq(["error"])
    end
  end

  describe "OpenSass configuration" do
    it "has OpenSass module defined" do
      expect(defined?(OpenSass)).to eq("constant")
    end

    it "has Configuration class" do
      expect(defined?(OpenSass::Configuration)).to eq("constant")
    end

    it "returns a configuration object" do
      expect(OpenSass.config).to be_a(OpenSass::Configuration)
    end

    it "has default app_name" do
      expect(OpenSass.config.app_name).to eq("OpenClawSaaS")
    end

    it "has default docker_host" do
      expect(OpenSass.config.docker_host).to eq("unix:///var/run/docker.sock")
    end

    it "has default openclaw_image" do
      expect(OpenSass.config.openclaw_image).to include("openclaw")
    end

    it "has port_range method" do
      expect(OpenSass.config.port_range).to be_a(Range)
    end

    it "allows configuration via block" do
      original = OpenSass.config.app_name
      OpenSass.configure do |config|
        config.app_name = "TestApp"
      end
      expect(OpenSass.config.app_name).to eq("TestApp")
      # Reset for other tests
      OpenSass.config.app_name = original
    end
  end

  describe "Directory structure" do
    it "has app/services directory" do
      expect(Dir.exist?(Rails.root.join("app/services"))).to be true
    end

    it "has spec/factories directory" do
      expect(Dir.exist?(Rails.root.join("spec/factories"))).to be true
    end

    it "has spec/services directory" do
      expect(Dir.exist?(Rails.root.join("spec/services"))).to be true
    end
  end
end
