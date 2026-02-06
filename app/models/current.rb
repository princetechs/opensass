# frozen_string_literal: true

class Current < ActiveSupport::CurrentAttributes
  attribute :user
  attribute :tenant
  attribute :request_id
  attribute :user_agent
  attribute :ip_address

  resets { Time.zone = nil }

  def user=(user)
    super
    self.tenant = user&.current_tenant
    Time.zone = user&.time_zone if user.respond_to?(:time_zone) && user.time_zone
  end
end
