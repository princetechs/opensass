FactoryBot.define do
  factory :post do
    title { "MyString" }
    slug { "MyString" }
    body { "MyText" }
    meta_description { "MyString" }
    meta_keywords { "MyString" }
    published_at { "2026-02-16 15:27:22" }
    author_name { "MyString" }
    reading_time_minutes { 1 }
    featured { false }
  end
end
