# frozen_string_literal: true

FactoryBot.define do
  factory :api_token do
    user
    tenant
    name { Faker::App.name }
    token_digest { Digest::SHA256.hexdigest(SecureRandom.hex(32)) }

    trait :expired do
      expires_at { 1.day.ago }
    end

    trait :revoked do
      revoked_at { 1.hour.ago }
    end

    trait :expiring_soon do
      expires_at { 1.hour.from_now }
    end

    trait :never_expires do
      expires_at { nil }
    end
  end
end
