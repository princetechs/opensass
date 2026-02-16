ActiveAdmin.register Tenant do
  menu priority: 2

  # Permit parameters
  permit_params :name, :subdomain, :plan, :active, :trial_ends_at, :settings

  # Filters
  filter :name
  filter :subdomain
  filter :plan, as: :select, collection: Tenant.plans
  filter :active
  filter :trial_ends_at
  filter :created_at
  filter :updated_at

  # Index page
  index do
    selectable_column
    id_column
    column :name
    column :subdomain do |tenant|
      link_to tenant.subdomain, admin_tenant_path(tenant)
    end
    column :plan do |tenant|
      status_tag tenant.plan
    end
    column :active do |tenant|
      status_tag (tenant.active ? 'active' : 'inactive'), class: (tenant.active ? 'yes' : 'no')
    end
    column :trial_status do |tenant|
      if tenant.trial_active?
        status_tag 'active trial', class: 'ok'
      elsif tenant.trial_expired?
        status_tag 'expired', class: 'error'
      else
        status_tag 'no trial', class: 'warning'
      end
    end
    column :projects_count do |tenant|
      tenant.projects.count
    end
    column :users_count do |tenant|
      tenant.users.count
    end
    column :created_at
    actions
  end

  # Show page
  show do
    attributes_table do
      row :id
      row :name
      row :subdomain
      row :plan do |tenant|
        status_tag tenant.plan
      end
      row :active do |tenant|
        status_tag (tenant.active ? 'active' : 'inactive'), class: (tenant.active ? 'yes' : 'no')
      end
      row :trial_ends_at
      row :owner do |tenant|
        if tenant.owner
          link_to tenant.owner.full_name, admin_user_path(tenant.owner)
        else
          'No owner'
        end
      end
      row :settings
      row :created_at
      row :updated_at
    end

    panel 'Projects' do
      table_for tenant.projects do
        column :name do |project|
          link_to project.name, admin_project_path(project)
        end
        column :status do |project|
          status_tag project.status
        end
        column :created_at
      end
    end

    panel 'Members' do
      table_for tenant.memberships.includes(:user) do
        column :user do |membership|
          link_to membership.user.full_name, admin_user_path(membership.user)
        end
        column :role do |membership|
          status_tag membership.role
        end
        column :created_at
      end
    end
  end

  # Form
  form do |f|
    f.semantic_errors
    f.inputs 'Tenant Details' do
      f.input :name, required: true
      f.input :subdomain, required: true, hint: 'Must start with letter, lowercase letters/numbers/hyphens only'
      f.input :plan, as: :select, collection: Tenant.plans, required: true
      f.input :active
      f.input :trial_ends_at, as: :datetime_select
      f.input :settings, as: :text, hint: 'JSON format settings (optional)'
    end
    f.actions
  end
end
