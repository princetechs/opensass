# frozen_string_literal: true

FactoryBot.define do
  factory :worker_node do
    cloud_provider
    sequence(:instance_id) { |n| "i-#{SecureRandom.hex(8)}" }
    public_ip { "10.0.0.#{rand(1..254)}" }
    status { "ready" }
    instance_type { "c7i-flex.large" }
    region { "ap-south-1" }
    total_memory_mb { 4096 }
    allocated_memory_mb { 0 }
    total_cpus { 2.0 }
    allocated_cpus { 0.0 }
    max_containers { 2 }
    container_count { 0 }
    ssh_user { "ec2-user" }
    ssh_private_key { OpenSSL::PKey::RSA.new(2048).to_pem }
    launched_at { Time.current }

    trait :ready do
      status { "ready" }
    end

    trait :full do
      status { "full" }
      allocated_memory_mb { 3840 }
      allocated_cpus { 2.0 }
      container_count { 2 }
    end

    trait :warm_stopped do
      status { "warm_stopped" }
      allocated_memory_mb { 0 }
      allocated_cpus { 0.0 }
      container_count { 0 }
    end

    trait :starting do
      status { "starting" }
    end

    trait :draining do
      status { "draining" }
      container_count { 0 }
    end

    trait :local do
      public_ip { "127.0.0.1" }
      instance_id { nil }
      cloud_provider { nil }
    end

    trait :with_capacity do
      allocated_memory_mb { 0 }
      container_count { 0 }
    end

    trait :no_capacity do
      allocated_memory_mb { 3840 }
      allocated_cpus { 2.0 }
      container_count { 2 }
    end
  end
end
