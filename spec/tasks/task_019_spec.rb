require 'rails_helper'

RSpec.describe 'Task 019: UI Views', type: :system do
  let(:user) { create(:user) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant) }

  before do
    driven_by(:rack_test)
    login_as user # Use Warden helper for system specs usually, or sign_in if helpers included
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
      visit new_project_path
      fill_in 'Name', with: 'New Test Project'
      fill_in 'Description', with: 'A test description'
      click_button 'Create Project' # Matches submit text "Create Project" or generic "Create Project"?
      # _form.html.erb uses generic f.submit with no text, so it defaults to "Create Project" or "Update Project".
      
      expect(page).to have_content('Project created') # Depends on changes in controller flash messages?
      # Wait, controller messages might be "Project was successfully created."
      # I'll check if I need to adjust expectation.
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
