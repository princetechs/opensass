FactoryBot.define do
  factory :api_token do
    user { nil }
    tenant { nil }
    name { "MyString" }
    token_digest { "MyString" }
    last_used_at { "2026-02-05 18:03:58" }
    expires_at { "2026-02-05 18:03:58" }
    revoked_at { "2026-02-05 18:03:58" }
  end
end
