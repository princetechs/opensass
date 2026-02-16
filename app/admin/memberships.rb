ActiveAdmin.register Membership do
  menu priority: 6

  # Permit parameters
  permit_params :user_id, :tenant_id, :role, :accepted_at

  # Filters
  filter :user
  filter :tenant
  filter :role, as: :select, collection: Membership.roles
  filter :accepted_at
  filter :created_at

  # Scopes
  scope :all, default: true
  scope :accepted
  scope :pending
  scope :owners
  scope :admins

  # Index page
  index do
    selectable_column
    id_column
    column :user do |membership|
      link_to membership.user.full_name, admin_user_path(membership.user)
    end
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
    column :created_at
    actions defaults: true do |membership|
      unless membership.accepted?
        link_to 'Accept', accept_admin_membership_path(membership), method: :post, class: 'member_link'
      end
    end
  end

  # Show page
  show do
    attributes_table do
      row :id
      row :user do |membership|
        link_to membership.user.full_name, admin_user_path(membership.user)
      end
      row :tenant do |membership|
        link_to membership.tenant.name, admin_tenant_path(membership.tenant)
      end
      row :role do |membership|
        status_tag membership.role
      end
      row :status do |membership|
        if membership.accepted?
          status_tag 'accepted', class: 'ok'
        else
          status_tag 'pending', class: 'warning'
        end
      end
      row :accepted_at
      row :created_at
      row :updated_at
    end
  end

  # Form
  form do |f|
    f.semantic_errors
    f.inputs 'Membership Details' do
      f.input :user, as: :select, collection: User.all.map { |u| [u.full_name, u.id] }
      f.input :tenant, as: :select, collection: Tenant.all.map { |t| [t.name, t.id] }
      f.input :role, as: :select, collection: Membership.roles
      f.input :accepted_at, as: :datetime_select
    end
    f.actions
  end

  # Custom action to accept membership
  member_action :accept, method: :post do
    resource.accept!
    redirect_to admin_membership_path(resource), notice: 'Membership has been accepted'
  end
end
