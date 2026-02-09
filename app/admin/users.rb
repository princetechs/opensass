ActiveAdmin.register User do
  menu priority: 1

  # Permit parameters
  permit_params :email, :password, :password_confirmation, :first_name, :last_name, :admin

  # Filters
  filter :email
  filter :first_name
  filter :last_name
  filter :admin
  filter :confirmed_at
  filter :sign_in_count
  filter :current_sign_in_at
  filter :last_sign_in_at
  filter :created_at

  # Index page
  index do
    selectable_column
    id_column
    column :full_name do |user|
      link_to user.full_name, admin_user_path(user)
    end
    column :email
    column :admin do |user|
      status_tag (user.admin? ? 'admin' : 'user'), class: (user.admin? ? 'yes' : 'no')
    end
    column :confirmed do |user|
      status_tag (user.confirmed? ? 'confirmed' : 'pending'), class: (user.confirmed? ? 'ok' : 'warning')
    end
    column :sign_in_count
    column :last_sign_in_at
    column :tenants_count do |user|
      user.tenants.count
    end
    column :created_at
    actions
  end

  # Show page
  show do
    attributes_table do
      row :id
      row :email
      row :full_name do |user|
        user.full_name
      end
      row :first_name
      row :last_name
      row :admin do |user|
        status_tag (user.admin? ? 'admin' : 'user'), class: (user.admin? ? 'yes' : 'no')
      end
      row :confirmed do |user|
        status_tag (user.confirmed? ? 'confirmed' : 'pending'), class: (user.confirmed? ? 'ok' : 'warning')
      end
      row :confirmed_at
      row :sign_in_count
      row :current_sign_in_at
      row :last_sign_in_at
      row :current_sign_in_ip
      row :last_sign_in_ip
      row :created_at
      row :updated_at
    end

    panel 'Tenants & Memberships' do
      table_for user.memberships.includes(:tenant) do
        column :tenant do |membership|
          link_to membership.tenant.name, admin_tenant_path(membership.tenant)
        end
        column :role do |membership|
          status_tag membership.role
        end
        column :status do |membership|
          if membership.accepted?
            status_tag 'accepted', class: 'ok'
          else
            status_tag 'pending', class: 'warning'
          end
        end
        column :accepted_at
      end
    end

    panel 'Created Projects' do
      table_for user.created_projects do
        column :name do |project|
          link_to project.name, admin_project_path(project)
        end
        column :tenant do |project|
          link_to project.tenant.name, admin_tenant_path(project.tenant)
        end
        column :status do |project|
          status_tag project.status
        end
        column :created_at
      end
    end

    panel 'API Keys' do
      table_for user.user_api_keys do
        column :provider do |key|
          status_tag key.provider
        end
        column :name do |key|
          key.display_name
        end
        column :enabled do |key|
          status_tag (key.enabled ? 'enabled' : 'disabled'), class: (key.enabled ? 'yes' : 'no')
        end
        column :created_at
      end
    end
  end

  # Form
  form do |f|
    f.semantic_errors
    f.inputs 'User Details' do
      f.input :email
      f.input :password, hint: 'Leave blank to keep current password'
      f.input :password_confirmation
      f.input :first_name
      f.input :last_name
      f.input :admin
    end
    f.actions
  end
end
