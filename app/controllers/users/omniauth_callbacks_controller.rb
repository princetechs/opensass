# frozen_string_literal: true

class Users::OmniauthCallbacksController < Devise::OmniauthCallbacksController
  def google_oauth2
    @user = User.from_omniauth(request.env["omniauth.auth"])

    Rails.logger.info "[OAuth] User #{@user.email} persisted=#{@user.persisted?} confirmed=#{@user.confirmed_at.present?} errors=#{@user.errors.full_messages}"

    if @user.persisted?
      ensure_tenant_exists(@user)
      sign_in(:user, @user)
      flash[:notice] = "Successfully authenticated from Google account."
      redirect_to dashboard_path
    else
      session["devise.google_data"] = request.env["omniauth.auth"].except(:extra)
      redirect_to new_user_registration_url, alert: @user.errors.full_messages.join("\n")
    end
  end

  def failure
    redirect_to root_path, alert: "Authentication failed. Please try again."
  end

  private

  def ensure_tenant_exists(user)
    return if user.tenants.any?

    tenant = Tenant.create!(
      name: "#{user.first_name}'s Workspace",
      subdomain: user.email.split("@").first.parameterize.gsub(/[^a-z0-9]/, "")[0..20] + "-#{SecureRandom.hex(3)}",
      plan: "free",
      active: true
    )
    Membership.create!(user: user, tenant: tenant, role: "owner", accepted_at: Time.current)
  end
end
