# frozen_string_literal: true

FactoryBot.define do
  factory :user do
    first_name { Faker::Name.first_name }
    last_name { Faker::Name.last_name }
    email { Faker::Internet.unique.email(domain: 'gmail.com') }
    password { "password123" }
    password_confirmation { "password123" }
    confirmed_at { Time.current }

    trait :unconfirmed do
      confirmed_at { nil }
      after(:build) { |user| user.skip_confirmation_notification! }
      after(:create) { |user| user.skip_confirmation_notification! }
    end

    trait :admin do
      admin { true }
    end

    trait :active_subscriber do
      subscription_status { "active" }
      subscription_ends_at { 30.days.from_now }
      payment_customer_id { "cust_#{SecureRandom.hex(6)}" }
    end

    trait :trial_user do
      subscription_status { "trial" }
      trial_ends_at { 1.day.from_now }
    end

    trait :cancelled_subscriber do
      subscription_status { "cancelled" }
      subscription_ends_at { 7.days.from_now }
      payment_customer_id { "cust_#{SecureRandom.hex(6)}" }
    end
  end
end
