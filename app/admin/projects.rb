ActiveAdmin.register Project do
  menu priority: 3

  # Permit parameters
  permit_params :name, :description, :tenant_id, :created_by_id, :server_plan

  # Filters
  filter :name
  filter :tenant
  filter :created_by, as: :select, collection: -> { User.all.map { |u| [u.full_name, u.id] } }
  filter :status, as: :select, collection: ['pending_payment', 'pending', 'provisioning', 'running', 'stopped', 'error']
  filter :created_at
  filter :updated_at

  # Index page
  index do
    selectable_column
    id_column
    column :name do |project|
      link_to project.name, admin_project_path(project)
    end
    column :tenant do |project|
      link_to project.tenant.name, admin_tenant_path(project.tenant)
    end
    column :created_by do |project|
      link_to project.created_by.full_name, admin_user_path(project.created_by)
    end
    column :status do |project|
      status_tag project.status
    end
    column :container do |project|
      if project.container
        status_tag project.container.status
      else
        status_tag 'no container', class: 'error'
      end
    end
    column :created_at
    actions
  end

  # Show page
  show do
    attributes_table do
      row :id
      row :name
      row :description
      row :tenant do |project|
        link_to project.tenant.name, admin_tenant_path(project.tenant)
      end
      row :created_by do |project|
        link_to project.created_by.full_name, admin_user_path(project.created_by)
      end
      row :status do |project|
        status_tag project.status
      end
      row :webchat_url do |project|
        if project.webchat_url
          link_to 'Open Webchat', project.webchat_url, target: '_blank'
        else
          'Not available'
        end
      end
      row :api_url do |project|
        if project.api_url
          link_to 'API Endpoint', project.api_url, target: '_blank'
        else
          'Not available'
        end
      end
      row :created_at
      row :updated_at
    end

    panel 'Container' do
      if project.container
        attributes_table_for project.container do
          row :id do |container|
            link_to container.id, admin_container_path(container)
          end
          row :status do |container|
            status_tag container.status
          end
          row :docker_id
          row :host_port
          row :health_status do |container|
            if container.healthy?
              status_tag 'healthy', class: 'ok'
            else
              status_tag container.health_status || 'unknown', class: 'error'
            end
          end
          row :uptime do |container|
            container.uptime_formatted
          end
          row :started_at
          row :stopped_at
        end
      else
        div do
          'No container created yet'
        end
      end
    end

    panel 'LLM Configurations' do
      table_for project.llm_configs do
        column :provider
        column :model_name
        column :enabled do |config|
          status_tag (config.enabled ? 'enabled' : 'disabled'), class: (config.enabled ? 'yes' : 'no')
        end
        column :created_at
      end
    end
  end

  # Form
  form do |f|
    f.semantic_errors
    f.inputs 'Project Details' do
      f.input :name, required: true
      f.input :description
      f.input :tenant, as: :select, collection: Tenant.all.map { |t| [t.name, t.id] }, required: true
      f.input :created_by, as: :select, collection: User.all.map { |u| [u.full_name, u.id] }, required: true
      f.input :server_plan, as: :select, collection: ServerPlan.all.map { |p| [p.display_name, p.id] }, include_blank: 'Select a plan', hint: 'Server plan for project provisioning'
    end
    f.actions
  end
end
