# Task 019: UI Polish & Styling

## Objective
Create modern, styled views for the web interface.

## Prerequisites
- Task 011, Task 012 completed

## Steps

### 1. Create layout (`app/views/layouts/application.html.erb`)
```erb
<!DOCTYPE html>
<html>
<head>
  <title>OpenClawSaaS</title>
  <meta name="viewport" content="width=device-width,initial-scale=1">
  <%= csrf_meta_tags %>
  <%= csp_meta_tag %>
  <%= stylesheet_link_tag "application", "data-turbo-track": "reload" %>
  <%= javascript_importmap_tags %>
</head>
<body class="bg-gray-50 min-h-screen">
  <nav class="bg-gray-900 text-white p-4">
    <div class="container mx-auto flex justify-between items-center">
      <a href="/" class="text-xl font-bold">OpenClawSaaS</a>
      <% if current_user %>
        <span><%= current_user.email %> | <%= link_to 'Logout', destroy_user_session_path, method: :delete %></span>
      <% end %>
    </div>
  </nav>
  
  <main class="container mx-auto p-6">
    <% if notice %><div class="bg-green-100 border-l-4 border-green-500 p-4 mb-4"><%= notice %></div><% end %>
    <% if alert %><div class="bg-red-100 border-l-4 border-red-500 p-4 mb-4"><%= alert %></div><% end %>
    <%= yield %>
  </main>
</body>
</html>
```

### 2. Create projects index (`app/views/projects/index.html.erb`)
```erb
<div class="flex justify-between items-center mb-6">
  <h1 class="text-2xl font-bold">Projects</h1>
  <%= link_to 'New Project', new_project_path, class: 'bg-blue-600 text-white px-4 py-2 rounded hover:bg-blue-700' %>
</div>

<div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-3 gap-6">
  <% @projects.each do |project| %>
    <div class="bg-white rounded-lg shadow p-6">
      <div class="flex justify-between items-start mb-4">
        <h2 class="text-xl font-semibold"><%= link_to project.name, project %></h2>
        <span class="px-2 py-1 text-xs rounded <%= project.running? ? 'bg-green-100 text-green-800' : 'bg-gray-100 text-gray-600' %>">
          <%= project.status %>
        </span>
      </div>
      <p class="text-gray-600 mb-4"><%= truncate(project.description, length: 100) %></p>
      <% if project.container %>
        <div class="text-sm text-gray-500">Port: <%= project.container.host_port %></div>
      <% end %>
    </div>
  <% end %>
</div>
```

### 3. Create project show (`app/views/projects/show.html.erb`)
```erb
<div class="bg-white rounded-lg shadow p-6 mb-6">
  <div class="flex justify-between items-start mb-4">
    <div>
      <h1 class="text-2xl font-bold"><%= @project.name %></h1>
      <p class="text-gray-600"><%= @project.description %></p>
    </div>
    <div class="flex space-x-2">
      <%= link_to 'Edit', edit_project_path(@project), class: 'px-3 py-1 border rounded' %>
      <%= button_to 'Delete', @project, method: :delete, class: 'px-3 py-1 bg-red-600 text-white rounded', data: { confirm: 'Are you sure?' } %>
    </div>
  </div>

  <% if @container %>
    <div class="border-t pt-4 mt-4">
      <h3 class="font-semibold mb-2">Container</h3>
      <div class="grid grid-cols-2 md:grid-cols-4 gap-4 mb-4">
        <div>
          <span class="text-gray-500">Status</span>
          <div class="font-semibold"><%= @container.status %></div>
        </div>
        <div>
          <span class="text-gray-500">Port</span>
          <div class="font-semibold"><%= @container.host_port %></div>
        </div>
        <div>
          <span class="text-gray-500">Health</span>
          <div class="font-semibold"><%= @container.health_status %></div>
        </div>
        <div>
          <span class="text-gray-500">Uptime</span>
          <div class="font-semibold"><%= @container.uptime_formatted %></div>
        </div>
      </div>

      <div class="flex space-x-2">
        <% if @container.stopped? || @container.status == 'created' %>
          <%= button_to 'Start', start_project_container_path(@project), class: 'px-4 py-2 bg-green-600 text-white rounded' %>
        <% end %>
        <% if @container.running? %>
          <%= button_to 'Stop', stop_project_container_path(@project), class: 'px-4 py-2 bg-yellow-600 text-white rounded' %>
          <%= button_to 'Restart', restart_project_container_path(@project), class: 'px-4 py-2 bg-blue-600 text-white rounded' %>
          <%= link_to 'Logs', logs_project_container_path(@project), class: 'px-4 py-2 border rounded' %>
        <% end %>
      </div>

      <% if @project.webchat_url %>
        <div class="mt-4">
          <a href="<%= @project.webchat_url %>" target="_blank" class="text-blue-600 hover:underline">
            Open WebChat →
          </a>
        </div>
      <% end %>
    </div>
  <% else %>
    <div class="border-t pt-4 mt-4 text-gray-500">
      Container provisioning...
    </div>
  <% end %>
</div>
```

### 4. Create form partial (`app/views/projects/_form.html.erb`)
```erb
<%= form_with model: @project, class: 'bg-white rounded-lg shadow p-6' do |f| %>
  <% if @project.errors.any? %>
    <div class="bg-red-100 border-l-4 border-red-500 p-4 mb-4">
      <ul><% @project.errors.full_messages.each do |msg| %><li><%= msg %></li><% end %></ul>
    </div>
  <% end %>

  <div class="mb-4">
    <%= f.label :name, class: 'block text-sm font-medium mb-1' %>
    <%= f.text_field :name, class: 'w-full border rounded px-3 py-2', required: true %>
  </div>

  <div class="mb-4">
    <%= f.label :description, class: 'block text-sm font-medium mb-1' %>
    <%= f.text_area :description, rows: 3, class: 'w-full border rounded px-3 py-2' %>
  </div>

  <div class="flex justify-end space-x-2">
    <%= link_to 'Cancel', projects_path, class: 'px-4 py-2 border rounded' %>
    <%= f.submit class: 'px-4 py-2 bg-blue-600 text-white rounded cursor-pointer' %>
  </div>
<% end %>
```

## Test Cases (`spec/tasks/task_019_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 019: UI Views', type: :system do
  let(:user) { create(:user) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant) }

  before do
    driven_by(:rack_test)
    sign_in user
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
      click_button 'Create Project'

      expect(page).to have_content('Project created')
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
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_019_spec.rb
```
✅ All tests pass
