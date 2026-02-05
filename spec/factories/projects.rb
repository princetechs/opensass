# frozen_string_literal: true

FactoryBot.define do
  factory :project do
    tenant
    created_by factory: :user
    name { Faker::App.unique.name }
    description { Faker::Lorem.paragraph }
    status { "pending" }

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
      after(:create) do |project|
        create(:container, project: project)
      end
    end
  end
end
