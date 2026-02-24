# frozen_string_literal: true

FactoryBot.define do
  factory :project do
    tenant
    created_by factory: :user
    sequence(:name) { |n| "#{Faker::App.name} #{n}" }
    description { Faker::Lorem.paragraph }
    status { "pending" }
    subscription_status { "active" }
    server_plan { "standard" }

    trait :pending_payment do
      status { "pending_payment" }
    end

    trait :provisioning do
      status { "provisioning" }
    end

    trait :running do
      status { "running" }
    end

    trait :stopped do
      status { "stopped" }
    end

    trait :error do
      status { "error" }
    end

    trait :with_container do
      settings { { "webchat_enabled" => true } }
      after(:create) do |project|
        create(:container, project: project)
      end
    end
  end
end
