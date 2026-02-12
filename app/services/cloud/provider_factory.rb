# frozen_string_literal: true

module Cloud
  class ProviderFactory
    PROVIDERS = {
      "aws" => Cloud::AwsProvider,
      "hetzner" => Cloud::HetznerProvider
    }.freeze

    def self.for(cloud_provider)
      klass = PROVIDERS[cloud_provider.provider_type]
      raise "Unknown provider type: #{cloud_provider.provider_type}" unless klass
      klass.new(cloud_provider)
    end
  end
end
