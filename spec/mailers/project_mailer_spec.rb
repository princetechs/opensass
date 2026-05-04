# frozen_string_literal: true

require "rails_helper"

RSpec.describe ProjectMailer, type: :mailer do
  describe "#abandoned_checkout" do
    let(:tenant) { create(:tenant) }
    let(:user) { create(:user, first_name: "John", last_name: "Doe") }
    let(:project) { create(:project, tenant: tenant, created_by: user, name: "My Awesome App", status: "pending_payment") }
    let(:mail) { ProjectMailer.abandoned_checkout(project) }

    it "renders the headers" do
      expect(mail.subject).to eq("Complete your My Awesome App setup - 1mins.in")
      expect(mail.to).to eq([user.email])
      expect(mail.from).to eq(["noreply@1mins.in"])
    end

    it "renders the body" do
      expect(mail.body.encoded).to include("Hi #{user.full_name}")
      expect(mail.body.encoded).to include("My Awesome App")
      expect(mail.body.encoded).to include("Complete setup:")
      expect(mail.body.encoded).to include("1mins.in")
    end

    it "includes a project URL in the body" do
      # The exact URL will depend on your routing setup
      expect(mail.body.encoded).to include("/projects/#{project.id}")
    end

    it "includes the user's name in the greeting" do
      expect(mail.body.encoded).to include("Hi John Doe")
    end

    it "includes the project name in the email content" do
      expect(mail.body.encoded).to include('"My Awesome App"')
    end

    it "sends from the correct email address" do
      expect(mail.header["From"].to_s).to include("noreply@1mins.in")
      expect(mail.header["From"].to_s).to include("1mins.in")
    end

    it "has the correct content type" do
      expect(mail.content_type).to include("text/plain")
    end
  end

  describe "preview" do
    it "generates a preview for abandoned checkout email" do
      # This ensures the mailer can be previewed in development
      expect { ProjectMailer.abandoned_checkout(create(:project, :with_container)) }.not_to raise_error
    end
  end
end