ActiveAdmin.register LlmConfig do
  menu priority: 8, label: 'LLM Configs'

  # Permit parameters
  permit_params :project_id, :provider, :llm_model, :api_key, :enabled, :is_primary

  # Filters
  filter :project
  filter :provider, as: :select, collection: LlmConfig::PROVIDERS
  filter :llm_model
  filter :enabled
  filter :is_primary
  filter :created_at

  # Scopes
  scope :all, default: true
  scope :enabled
  scope :primary

  # Index page
  index do
    selectable_column
    id_column
    column :project do |config|
      link_to config.project.name, admin_project_path(config.project)
    end
    column :provider do |config|
      status_tag config.provider
    end
    column :llm_model
    column :has_api_key do |config|
      status_tag (config.has_api_key? ? 'yes' : 'no'), class: (config.has_api_key? ? 'yes' : 'error')
    end
    column :enabled do |config|
      status_tag (config.enabled ? 'enabled' : 'disabled'), class: (config.enabled ? 'yes' : 'no')
    end
    column :is_primary do |config|
      status_tag (config.is_primary ? 'primary' : 'secondary'), class: (config.is_primary ? 'yes' : 'no')
    end
    column :created_at
    actions
  end

  # Show page
  show do
    attributes_table do
      row :id
      row :project do |config|
        link_to config.project.name, admin_project_path(config.project)
      end
      row :provider do |config|
        status_tag config.provider
      end
      row :llm_model
      row :display_name do |config|
        config.display_name
      end
      row :has_api_key do |config|
        status_tag (config.has_api_key? ? 'yes' : 'no'), class: (config.has_api_key? ? 'yes' : 'error')
      end
      row :enabled do |config|
        status_tag (config.enabled ? 'enabled' : 'disabled'), class: (config.enabled ? 'yes' : 'no')
      end
      row :is_primary do |config|
        status_tag (config.is_primary ? 'primary' : 'secondary'), class: (config.is_primary ? 'yes' : 'no')
      end
      row :created_at
      row :updated_at
    end
  end

  # Form
  form do |f|
    f.semantic_errors
    f.inputs 'LLM Configuration Details' do
      f.input :project, as: :select, collection: Project.all.map { |p| [p.name, p.id] }
      f.input :provider, as: :select, collection: LlmConfig.providers.map { |p| [p.titleize, p] }
      f.input :llm_model
      f.input :api_key, hint: 'This will be encrypted when saved'
      f.input :enabled
      f.input :is_primary, hint: 'Only one config can be primary per project'
    end
    f.actions
  end
end
