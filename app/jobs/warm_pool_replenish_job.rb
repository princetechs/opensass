# frozen_string_literal: true

class WarmPoolReplenishJob < ApplicationJob
  queue_as :default

  # Ensures the warm pool has at least MINIMUM_WARM stopped instances ready.
  # Called after a warm instance is claimed or when pool is found empty.
  def perform
    manager = WarmPoolManager.new
    manager.ensure_warm_pool!
  end
end
