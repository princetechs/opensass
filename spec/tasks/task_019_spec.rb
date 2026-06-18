require 'rails_helper'

RSpec.describe 'Task 019: UI Views', type: :system do
  let(:user) { create(:user) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant) }

  before do
    driven_by(:rack_test)
    login_as user, scope: :user
    # stub current_tenant
    allow_any_instance_of(ApplicationController).to receive(:current_tenant).and_return(tenant)
  end

  describe 'Projects index' do
    it 'displays project list' do
      create(:project, tenant: tenant, name: 'Test Project', created_by: user)
      visit projects_path
      expect(page).to have_content('Test Project')
      expect(page).to have_link('New Project')
    end
  end

  describe 'Project show' do
    let(:project) { create(:project, tenant: tenant, created_by: user) }

    it 'displays project details' do
      visit project_path(project)
      expect(page).to have_content(project.name)
    end

    it 'shows container controls when container exists' do
      create(:container, project: project)
      visit project_path(project)
      expect(page).to have_button('Start')
    end
  end

  describe 'New project form' do
    it 'creates project' do
      allow_any_instance_of(Creem::Client).to receive(:create_checkout).and_raise(Creem::Client::ApiError, "offline")

      visit new_project_path
      fill_in 'project_name', with: 'New Test Project'
      click_button 'Continue to Payment'

      expect(page).to have_content('Project created')
      expect(Project.find_by(name: 'New Test Project')).to be_present
    end
  end

  describe 'Edit project form' do
    let(:project) { create(:project, tenant: tenant, created_by: user) }

    it 'updates project' do
      visit edit_project_path(project)
      fill_in 'Name', with: 'Updated Name'
      click_button 'Update Project'

      expect(page).to have_content('Project updated')
      expect(project.reload.name).to eq('Updated Name')
    end
  end
end
