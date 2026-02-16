ActiveAdmin.register Post do
  permit_params :title, :slug, :body, :meta_description, :meta_keywords, :published_at, :author_name, :featured
  
  # Custom index page
  index do
    selectable_column
    id_column
    column :title
    column :slug
    column :author_name
    column :published_at
    column :featured
    column :reading_time_minutes
    column :created_at
    actions
  end
  
  # Filters
  filter :title
  filter :author_name
  filter :published_at
  filter :featured
  filter :created_at
  
  # Show page
  show do
    attributes_table do
      row :title
      row :slug
      row :author_name
      row :published_at
      row :featured
      row :reading_time_minutes
      row :meta_description
      row :meta_keywords
      row :created_at
      row :updated_at
    end
    
    panel "Post Content" do
      div do
        simple_format(resource.body)
      end
    end
    
    panel "Preview" do
      div do
        link_to "View on Site", blog_post_path(resource), target: "_blank", class: "button"
      end
    end
  end
  
  # Form for editing
  form do |f|
    f.inputs "Post Details" do
      f.input :title
      f.input :slug, hint: "Leave blank to auto-generate from title"
      f.input :author_name
      f.input :featured
      f.input :published_at, as: :datetime_select, hint: "Leave blank for draft"
    end
    
    f.inputs "SEO" do
      f.input :meta_description, hint: "Recommended: 120-160 characters"
      f.input :meta_keywords, hint: "Comma-separated keywords"
    end
    
    f.inputs "Content" do
      f.input :body, as: :text, input_html: { rows: 20 }, hint: "Supports Markdown formatting"
    end
    
    f.actions
  end
  
  # Custom actions
  member_action :preview, method: :get do
    redirect_to blog_post_path(resource)
  end
  
  action_item :preview, only: :show do
    link_to "Preview on Site", blog_post_path(resource), target: "_blank"
  end
  
  # Scopes
  scope :all, default: true
  scope :published do |posts|
    posts.published
  end
  scope :drafts do |posts|
    posts.where(published_at: nil)
  end
  scope :featured do |posts|
    posts.where(featured: true)
  end
end