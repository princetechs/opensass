# frozen_string_literal: true

class BaseController < ApplicationController
  include TenantScoped
  include SubscriptionRequired

end

