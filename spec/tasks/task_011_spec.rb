# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Task 011: Web Projects Controller", type: :task do
  describe "Routes verification" do
    it "has projects routes defined" do
      expect(Rails.application.routes.recognize_path("/projects")).to include(controller: "projects", action: "index")
    end

    it "has marketing home as root" do
      expect(Rails.application.routes.recognize_path("/")).to include(controller: "pages", action: "home")
    end
  end

  describe "ProjectsController" do
    it "exists" do
      expect(defined?(ProjectsController)).to eq("constant")
    end

    it "inherits from BaseController" do
      expect(ProjectsController.superclass).to eq(BaseController)
    end
  end

  describe "DashboardController" do
    it "exists" do
      expect(defined?(DashboardController)).to eq("constant")
    end
  end

  describe "ContainerProvisionJob" do
    it "exists" do
      expect(defined?(ContainerProvisionJob)).to eq("constant")
    end

    let(:client) { mock_docker_client }
    let(:project) { create(:project) }

    before do
      stub_container_create(client)
      stub_container_lifecycle(client)
      stub_image_operations(client)
    end

    it "provisions container for project" do
      ContainerProvisionJob.perform_now(project.id)

      expect(project.reload.container).to be_present
    end

    it "auto-starts container by default" do
      ContainerProvisionJob.perform_now(project.id)

      expect(project.reload.container.running?).to be true
    end

    it "skips start with auto_start: false" do
      ContainerProvisionJob.perform_now(project.id, auto_start: false)

      expect(project.reload.container.created?).to be true
    end
  end

  describe "Request specs", type: :request do
    let(:user) { create(:user) }
    let(:tenant) { create(:tenant) }
    let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }

    before do
      sign_in user
      user.current_tenant = tenant
    end

    describe "GET /projects" do
      it "returns successful response" do
        get projects_path

        expect(response).to be_successful
      end
    end

    describe "GET /projects/new" do
      it "returns successful response" do
        get new_project_path

        expect(response).to be_successful
      end
    end

    describe "POST /projects" do
      let(:client) { mock_docker_client }

      before do
        stub_container_create(client)
        stub_container_lifecycle(client)
        stub_image_operations(client)
      end

      it "creates project" do
        expect {
          post projects_path, params: { project: { name: "Test Project", description: "A test" } }
        }.to change(Project, :count).by(1)
      end

      it "does not enqueue provision job before payment" do
        expect {
          post projects_path, params: { project: { name: "Test Project", server_plan: "standard" } }
        }.not_to have_enqueued_job(ContainerProvisionJob)

        expect(Project.last).to be_pending_payment
      end

      it "redirects to project on success" do
        post projects_path, params: { project: { name: "Test Project" } }

        expect(response).to redirect_to(Project.last)
      end
    end

    describe "GET /projects/:id" do
      let(:project) { create(:project, tenant: tenant, created_by: user) }

      it "returns successful response" do
        get project_path(project)

        expect(response).to be_successful
      end
    end

    describe "DELETE /projects/:id" do
      let!(:project) { create(:project, tenant: tenant, created_by: user) }
      let(:client) { mock_docker_client }

      before do
        stub_container_lifecycle(client)
      end

      it "deletes project" do
        expect {
          delete project_path(project)
        }.to change(Project, :count).by(-1)
      end
    end
  end
end
