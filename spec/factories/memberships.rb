# frozen_string_literal: true

FactoryBot.define do
  factory :membership do
    user
    tenant
    role { "member" }
    accepted_at { Time.current }

    trait :pending do
      accepted_at { nil }
    end

    trait :owner do
      role { "owner" }
    end

    trait :admin do
      role { "admin" }
    end

    trait :member do
      role { "member" }
    end
  end
end
