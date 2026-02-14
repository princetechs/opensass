# frozen_string_literal: true

class Users::OmniauthCallbacksController < Devise::OmniauthCallbacksController
  def google_oauth2
    @user = User.from_omniauth(request.env["omniauth.auth"])

    if @user.persisted?
      ensure_tenant_exists(@user)
      flash[:notice] = I18n.t("devise.omniauth_callbacks.success", kind: "Google")
      sign_in_and_redirect @user, event: :authentication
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
