class ApplicationController < ActionController::Base
  # Only allow modern browsers supporting webp images, web push, badges, import maps, CSS nesting, and CSS :has.
  allow_browser versions: :modern
  before_action :configure_permitted_parameters, if: :devise_controller?

  protected

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [:first_name, :last_name])
    devise_parameter_sanitizer.permit(:account_update, keys: [:first_name, :last_name])
  end

  def current_tenant
    return unless current_user
    @current_tenant ||= current_user.current_tenant
  end
  helper_method :current_tenant

  # After sign in, go to dashboard
  def after_sign_in_path_for(resource)
    # Send new users straight to project creation — skip the empty dashboard
    if resource.is_a?(User) && resource.tenant&.projects&.count&.zero?
      new_project_path
    else
      dashboard_path
    end
  end
end

