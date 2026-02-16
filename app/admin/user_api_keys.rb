ActiveAdmin.register UserApiKey do
  menu priority: 7, label: 'User API Keys'

  # Permit parameters
  permit_params :user_id, :provider, :api_key, :name, :enabled

  # Filters
  filter :user
  filter :provider, as: :select, collection: UserApiKey::PROVIDERS
  filter :enabled
  filter :created_at

  # Scopes
  scope :all, default: true
  scope :enabled

  # Index page
  index do
    selectable_column
    id_column
    column :user do |key|
      link_to key.user.full_name, admin_user_path(key.user)
    end
    column :provider do |key|
      status_tag key.provider
    end
    column :name do |key|
      key.display_name
    end
    column :api_key do |key|
      key.masked_key
    end
    column :enabled do |key|
      status_tag (key.enabled ? 'enabled' : 'disabled'), class: (key.enabled ? 'yes' : 'no')
    end
    column :created_at
    actions
  end

  # Show page
  show do
    attributes_table do
      row :id
      row :user do |key|
        link_to key.user.full_name, admin_user_path(key.user)
      end
      row :provider do |key|
        status_tag key.provider
      end
      row :name
      row :display_name do |key|
        key.display_name
      end
      row :api_key do |key|
        key.masked_key
      end
      row :enabled do |key|
        status_tag (key.enabled ? 'enabled' : 'disabled'), class: (key.enabled ? 'yes' : 'no')
      end
      row :created_at
      row :updated_at
    end
  end

  # Form
  form do |f|
    f.semantic_errors
    f.inputs 'User API Key Details' do
      f.input :user, as: :select, collection: User.all.map { |u| [u.full_name, u.id] }
      f.input :provider, as: :select, collection: UserApiKey.provider_options
      f.input :name
      f.input :api_key, hint: 'This will be encrypted when saved'
      f.input :enabled
    end
    f.actions
  end
end
