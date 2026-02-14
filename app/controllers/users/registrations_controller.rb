# frozen_string_literal: true

class Users::RegistrationsController < Devise::RegistrationsController
  # Rate limit: max 5 signups per IP per hour
  before_action :check_registration_rate, only: [:create]

  protected

  def after_inactive_sign_up_path_for(_resource)
    new_user_session_path
  end

  private

  def check_registration_rate
    key = "signup_rate:#{request.remote_ip}"
    count = Rails.cache.fetch(key, expires_in: 1.hour, raw: true) { 0 }

    if count.to_i >= 5
      flash[:alert] = "Too many signup attempts. Please try again later."
      redirect_to new_user_registration_path
      return
    end

    Rails.cache.increment(key)
  end
end
