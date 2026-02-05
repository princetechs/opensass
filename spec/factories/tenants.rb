# frozen_string_literal: true

FactoryBot.define do
  factory :tenant do
    name { Faker::Company.name }
    subdomain { Faker::Internet.unique.slug(glue: "-") }
    plan { "free" }
    active { true }
    settings { {} }

    trait :inactive do
      active { false }
    end

    trait :starter do
      plan { "starter" }
    end

    trait :pro do
      plan { "pro" }
    end

    trait :enterprise do
      plan { "enterprise" }
    end

    trait :trial do
      trial_ends_at { 14.days.from_now }
    end

    trait :trial_expired do
      trial_ends_at { 1.day.ago }
    end
  end
end
