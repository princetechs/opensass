# Task 032: Cancel & Reactivate Subscription

## Objective
Allow users to cancel their Dodo Payments subscription at the **project level** from the project show page. Cancelled projects show a "Reactivate" option. Cancellation stops the container at end of billing period; reactivation resumes it.

## Prerequisites
- Project + Container models
- Dodo Payments integration
- Project show page (`app/views/projects/show.html.erb`)

## Steps

### 1. Add subscription_status to projects
- Add `subscription_status` field to projects if not present (values: active, cancelled, expired)
- Default: "active" for running projects

### 2. Routes
```ruby
resources :projects do
  member do
    post :cancel_subscription
    post :reactivate_subscription
  end
end
```

### 3. ProjectsController actions
- `cancel_subscription`: Set project subscription_status to "cancelled", call Dodo API if subscription_id present
- `reactivate_subscription`: Set project subscription_status to "active", call Dodo API to reactivate, restart container if stopped

### 4. Project show page UI
- When project is active: show subtle "Cancel Subscription" button in Instance Control card
- When project is cancelled: show "Reactivated" button (prominent) and "Subscription cancelled — active until [date]" notice
- Confirmation dialog on cancel

### 5. Container cleanup on expiry
- When subscription expires, stop the container (handled by webhook)

## Test Cases

```ruby
# spec/tasks/task_032_spec.rb
require 'rails_helper'

RSpec.describe "Task 032: Cancel & Reactivate Subscription", type: :request do
  let(:user) { create(:user, :active_subscriber) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant, role: "owner") }
  let(:project) { create(:project, tenant: tenant, status: "running", created_by: user, subscription_status: "active") }

  before { sign_in user }

  describe "POST /projects/:id/cancel_subscription" do
    context "with active project" do
      it "cancels the project subscription" do
        post cancel_subscription_project_path(project)
        project.reload
        expect(project.subscription_status).to eq("cancelled")
      end

      it "redirects to project with notice" do
        post cancel_subscription_project_path(project)
        expect(response).to redirect_to(project_path(project))
        expect(flash[:notice]).to include("cancelled")
      end
    end

    context "with already cancelled project" do
      before { project.update!(subscription_status: "cancelled") }

      it "redirects with alert" do
        post cancel_subscription_project_path(project)
        expect(response).to redirect_to(project_path(project))
        expect(flash[:alert]).to be_present
      end
    end
  end

  describe "POST /projects/:id/reactivate_subscription" do
    before { project.update!(subscription_status: "cancelled") }

    it "reactivates the project subscription" do
      post reactivate_subscription_project_path(project)
      project.reload
      expect(project.subscription_status).to eq("active")
    end

    it "redirects to project with notice" do
      post reactivate_subscription_project_path(project)
      expect(response).to redirect_to(project_path(project))
      expect(flash[:notice]).to include("reactivated")
    end
  end

  describe "Project show page" do
    it "shows cancel button for active projects" do
      get project_path(project)
      expect(response.body).to include("Cancel Subscription")
    end

    it "shows reactivate button for cancelled projects" do
      project.update!(subscription_status: "cancelled")
      get project_path(project)
      expect(response.body).to include("Reactivate")
    end

    it "does not show cancel for cancelled projects" do
      project.update!(subscription_status: "cancelled")
      get project_path(project)
      expect(response.body).not_to include("Cancel Subscription")
    end
  end
end
```

## Success Criteria
- [ ] Cancel button on project show page (active projects only)
- [ ] Reactivate button on project show page (cancelled projects only)  
- [ ] Dodo API called on cancel/reactivate
- [ ] Confirmation dialog on cancel
- [ ] Project subscription_status updates correctly
- [ ] All test cases pass: `bundle exec rspec spec/tasks/task_032_spec.rb`
