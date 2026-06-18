require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Opensass
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 8.0

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[assets tasks])

    if ENV["RAILS_ENV"] == "test"
      config.credentials.content_path = Rails.root.join("config/credentials/test.yml.enc")
      config.credentials.key_path = Rails.root.join("config/credentials/test.key")
      config.active_record.encryption.primary_key = "test_primary_key_12345678901234"
      config.active_record.encryption.deterministic_key = "test_deterministic_key_12345678"
      config.active_record.encryption.key_derivation_salt = "test_key_derivation_salt_123456"
    end

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")
  end
end
