ActiveAdmin.register Container do
  menu priority: 4

  # Disable new action since containers are provisioned automatically
  actions :all, except: [:new, :create]

  # Permit parameters (for updates only)
  permit_params :health_status

  # Filters
  filter :project
  filter :status, as: :select, collection: ['created', 'running', 'stopped', 'error', 'removed']
  filter :health_status
  filter :docker_id
  filter :host_port
  filter :started_at
  filter :stopped_at
  filter :created_at

  # Index page
  index do
    selectable_column
    id_column
    column :project do |container|
      link_to container.project.name, admin_project_path(container.project)
    end
    column :docker_name do |container|
      container.docker_name
    end
    column :status do |container|
      status_tag container.status
    end
    column :health_status do |container|
      if container.healthy?
        status_tag 'healthy', class: 'ok'
      else
        status_tag container.health_status || 'unknown', class: 'error'
      end
    end
    column :host_port
    column :uptime do |container|
      container.uptime_formatted
    end
    column :started_at
    actions
  end

  # Show page
  show do
    attributes_table do
      row :id
      row :project do |container|
        link_to container.project.name, admin_project_path(container.project)
      end
      row :docker_id
      row :docker_name do |container|
        container.docker_name
      end
      row :host_port
      row :status do |container|
        status_tag container.status
      end
      row :health_status do |container|
        if container.healthy?
          status_tag 'healthy', class: 'ok'
        else
          status_tag container.health_status || 'unknown', class: 'error'
        end
      end
      row :last_health_check
      row :uptime do |container|
        container.uptime_formatted
      end
      row :started_at
      row :stopped_at
      row :created_at
      row :updated_at
    end
  end

  # Form (for edit only - health_status updates)
  form do |f|
    f.semantic_errors
    f.inputs 'Container Details' do
      f.input :project, as: :select, collection: Project.all.map { |p| [p.name, p.id] }, input_html: { disabled: true }
      f.input :docker_id, input_html: { disabled: true }
      f.input :host_port, input_html: { disabled: true }
      f.input :status, input_html: { disabled: true }, hint: 'Status is managed by AASM state machine'
      f.input :health_status, hint: 'Only field that can be manually updated'
    end
    f.actions
  end
end
