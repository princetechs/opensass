# frozen_string_literal: true

FactoryBot.define do
  factory :container do
    project
    docker_id { SecureRandom.hex(32) }
    status { "created" }
    host_port { rand(19000..20000) }
    health_status { "unknown" }

    trait :running do
      status { "running" }
      started_at { 1.hour.ago }
    end

    trait :stopped do
      status { "stopped" }
      stopped_at { 30.minutes.ago }
    end

    trait :error do
      status { "error" }
    end

    trait :healthy do
      health_status { "healthy" }
      last_health_check { 1.minute.ago }
    end

    trait :unhealthy do
      health_status { "unhealthy" }
      last_health_check { 1.minute.ago }
    end

    trait :old_stopped do
      status { "stopped" }
      stopped_at { 10.days.ago }
    end
  end
end
