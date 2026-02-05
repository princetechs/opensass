# frozen_string_literal: true

FactoryBot.define do
  factory :llm_config do
    project
    provider { "openai" }
    llm_model { "gpt-4o" }
    api_key { "sk-test-#{SecureRandom.hex(24)}" }
    is_primary { false }
    enabled { true }

    trait :primary do
      is_primary { true }
    end

    trait :disabled do
      enabled { false }
    end

    trait :anthropic do
      provider { "anthropic" }
      llm_model { "claude-3-opus" }
      api_key { "sk-ant-#{SecureRandom.hex(24)}" }
    end

    trait :google do
      provider { "google" }
      llm_model { "gemini-pro" }
    end

    trait :ollama do
      provider { "ollama" }
      llm_model { "llama3" }
      api_key { nil }
    end
  end
end
