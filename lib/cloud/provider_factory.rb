# frozen_string_literal: true

require_relative "./aws_provider"
require_relative "./hetzner_provider"

module StackOrchestrator
  module Cloud
    class ProviderFactory
      def self.for(provider_type, config)
        case provider_type.to_s
        when "aws" then AwsProvider.new(config)
        when "hetzner" then HetznerProvider.new(config)
        else
          raise "Unknown provider type: #{provider_type}"
        end
      end
    end
  end
end
