# frozen_string_literal: true

class ApiTokenCleanupJob < ApplicationJob
  queue_as :low

  def perform
    # Delete tokens expired more than 30 days ago
    ApiToken.where("expires_at < ?", 30.days.ago).destroy_all

    # Delete tokens revoked more than 90 days ago
    ApiToken.where("revoked_at < ?", 90.days.ago).destroy_all
  end
end
