# frozen_string_literal: true

FactoryBot.define do
  factory :cloud_provider do
    sequence(:name) { |n| "provider-#{n}" }
    provider_type { "aws" }
    region { "ap-south-1" }
    api_credentials { "{}" }
    active { true }
    tenant { nil } # platform-level

    trait :aws do
      provider_type { "aws" }
    end

    trait :hetzner do
      provider_type { "hetzner" }
    end
  end
end
