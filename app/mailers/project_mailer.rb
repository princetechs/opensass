# frozen_string_literal: true

class ProjectMailer < ApplicationMailer
  default from: "1mins.in <noreply@1mins.in>"

  def abandoned_checkout(project)
    @project = project
    @user = project.created_by
    @setup_url = project_setup_url(project)

    mail(
      to: @user.email,
      subject: "Complete your #{@project.name} setup - 1mins.in"
    )
  end

  private

  def project_setup_url(project)
    # Assuming projects are accessed via /projects/:id or similar
    # Adjust this URL based on your actual routing
    Rails.application.routes.url_helpers.project_url(
      project,
      host: Rails.application.config.action_mailer.default_url_options[:host],
      protocol: Rails.application.config.action_mailer.default_url_options[:protocol]
    )
  end
end