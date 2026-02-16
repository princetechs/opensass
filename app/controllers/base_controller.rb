# frozen_string_literal: true

class BaseController < ApplicationController
  include TenantScoped
  # include SubscriptionRequired  # Disabled — payments handled per-project via Polar

end

