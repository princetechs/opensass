# frozen_string_literal: true

class TenantsController < ApplicationController
  before_action :authenticate_user!

  def new
    @tenant = Tenant.new
  end

  def create
    @tenant = Tenant.new(tenant_params)
    @tenant.active = true
    
    if @tenant.save
      current_user.memberships.create!(
        tenant: @tenant,
        role: "owner",
        accepted_at: Time.current
      )
      current_user.update!(current_tenant: @tenant)
      
      redirect_to root_path, notice: "Organization created successfully!"
    else
      render :new, status: :unprocessable_entity
    end
  end

  private

  def tenant_params
    params.require(:tenant).permit(:name, :subdomain, :plan)
  end
end
