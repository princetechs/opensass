# frozen_string_literal: true

require "rails_helper"

RSpec.describe AbandonedCheckoutJob, type: :job do
  describe "#perform" do
    let(:tenant) { create(:tenant) }
    let(:user) { create(:user) }
    
    let!(:old_pending_project) do
      create(:project, 
             tenant: tenant,
             created_by: user,
             status: "pending_payment",
             created_at: 25.hours.ago)
    end
    
    let!(:recent_pending_project) do
      create(:project,
             tenant: tenant, 
             created_by: user,
             status: "pending_payment",
             created_at: 2.hours.ago)
    end
    
    let!(:paid_project) do
      create(:project,
             tenant: tenant,
             created_by: user, 
             status: "pending",
             created_at: 25.hours.ago)
    end

    before do
      allow(ProjectMailer).to receive(:abandoned_checkout).and_call_original
    end

    it "sends emails to projects with pending payment older than 24 hours" do
      mailer_spy = instance_double(ActionMailer::MessageDelivery)
      allow(ProjectMailer).to receive(:abandoned_checkout).with(old_pending_project).and_return(mailer_spy)
      allow(mailer_spy).to receive(:deliver_now)

      AbandonedCheckoutJob.new.perform

      expect(ProjectMailer).to have_received(:abandoned_checkout).with(old_pending_project)
      expect(mailer_spy).to have_received(:deliver_now)
    end

    it "does not send emails to recent pending projects" do
      AbandonedCheckoutJob.new.perform
      
      expect(ProjectMailer).not_to have_received(:abandoned_checkout).with(recent_pending_project)
    end

    it "does not send emails to paid projects" do
      AbandonedCheckoutJob.new.perform
      
      expect(ProjectMailer).not_to have_received(:abandoned_checkout).with(paid_project)
    end

    it "logs successful email sends" do
      mailer_spy = instance_double(ActionMailer::MessageDelivery)
      allow(ProjectMailer).to receive(:abandoned_checkout).with(old_pending_project).and_return(mailer_spy)
      allow(mailer_spy).to receive(:deliver_now)
      allow(Rails.logger).to receive(:info)

      AbandonedCheckoutJob.new.perform

      expect(Rails.logger).to have_received(:info).with(/Sent abandoned checkout email for project #{old_pending_project.id}/)
    end

    it "logs errors but continues processing when email fails" do
      mailer_spy = instance_double(ActionMailer::MessageDelivery)
      allow(ProjectMailer).to receive(:abandoned_checkout).with(old_pending_project).and_return(mailer_spy)
      allow(mailer_spy).to receive(:deliver_now).and_raise(StandardError, "SMTP Error")
      allow(Rails.logger).to receive(:error)
      allow(Rails.logger).to receive(:info)

      expect { AbandonedCheckoutJob.new.perform }.not_to raise_error

      expect(Rails.logger).to have_received(:error).with(/Failed to send abandoned checkout email for project #{old_pending_project.id}: SMTP Error/)
    end
  end
end