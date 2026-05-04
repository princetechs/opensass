# frozen_string_literal: true

class AbandonedCheckoutJob < ApplicationJob
  queue_as :default

  def perform
    # Find projects with payment_status='pending_payment' older than 24 hours
    abandoned_projects = Project.where(status: 'pending_payment')
                                .where('created_at < ?', 24.hours.ago)
                                .includes(:tenant, :created_by)

    abandoned_projects.find_each do |project|
      begin
        ProjectMailer.abandoned_checkout(project).deliver_now
        Rails.logger.info "Sent abandoned checkout email for project #{project.id} (#{project.name}) to #{project.created_by.email}"
      rescue => e
        Rails.logger.error "Failed to send abandoned checkout email for project #{project.id}: #{e.message}"
        # Don't raise to allow other emails to be sent
      end
    end

    Rails.logger.info "AbandonedCheckoutJob completed. Processed #{abandoned_projects.count} projects."
  end
end