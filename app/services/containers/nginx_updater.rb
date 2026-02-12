# frozen_string_literal: true

module Containers
  class NginxUpdater
    SCRIPT = "/home/ec2-user/.openclaw/workspace/opensass/scripts/update-nginx-ports.sh"

    def self.call
      Rails.logger.info("[NginxUpdater] Updating nginx tenant ports...")
      output = `#{SCRIPT} 2>&1`
      success = $?.success?
      Rails.logger.info("[NginxUpdater] #{success ? 'OK' : 'FAILED'}: #{output.strip}")
      success
    end
  end
end
