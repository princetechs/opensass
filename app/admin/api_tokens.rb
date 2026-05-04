ActiveAdmin.register ApiToken do
  menu priority: 5, label: 'API Tokens'

  # Permit parameters
  permit_params :name, :user_id, :tenant_id, :expires_at

  # Filters
  filter :name
  filter :user
  filter :tenant
  filter :revoked_at
  filter :expires_at
  filter :last_used_at
  filter :created_at

  # Scopes
  scope :all, default: true
  scope :active
  scope :expired
  scope :revoked

  # Index page
  index do
    selectable_column
    id_column
    column :name
    column :user do |token|
      link_to token.user.full_name, admin_user_path(token.user)
    end
    column :tenant do |token|
      link_to token.tenant.name, admin_tenant_path(token.tenant)
    end
    column :status do |token|
      if token.revoked?
        status_tag 'revoked', class: 'error'
      elsif token.expired?
        status_tag 'expired', class: 'warning'
      else
        status_tag 'active', class: 'ok'
      end
    end
    column :last_used_at
    column :expires_at
    column :created_at
    actions defaults: true do |token|
      unless token.revoked?
        link_to 'Revoke', revoke_admin_api_token_path(token), method: :post, data: { confirm: 'Are you sure?' }, class: 'member_link'
      end
    end
  end

  # Show page
  show do
    attributes_table do
      row :id
      row :name
      row :user do |token|
        link_to token.user.full_name, admin_user_path(token.user)
      end
      row :tenant do |token|
        link_to token.tenant.name, admin_tenant_path(token.tenant)
      end
      row :token_preview do |token|
        token.token_preview
      end
      row :status do |token|
        if token.revoked?
          status_tag 'revoked', class: 'error'
        elsif token.expired?
          status_tag 'expired', class: 'warning'
        else
          status_tag 'active', class: 'ok'
        end
      end
      row :valid_for_use do |token|
        status_tag (token.valid_for_use? ? 'yes' : 'no'), class: (token.valid_for_use? ? 'yes' : 'no')
      end
      row :last_used_at
      row :expires_at
      row :revoked_at
      row :created_at
      row :updated_at
    end
  end

  # Custom controller for token generation
  controller do
    def create
      @user = User.find(permitted_params[:api_token][:user_id])
      @tenant = Tenant.find(permitted_params[:api_token][:tenant_id])
      
      expires_in = if permitted_params[:api_token][:expires_at].present?
        expires_at = permitted_params[:api_token][:expires_at]
        expires_at.to_time - Time.current if expires_at.to_time > Time.current
      end
      
      @api_token, token = ApiToken.generate(
        user: @user,
        tenant: @tenant, 
        name: permitted_params[:api_token][:name],
        expires_in: expires_in
      )
      
      if @api_token.persisted?
        # Store the actual token temporarily for display (security note: only shown once)
        flash[:notice] = "API Token created successfully. Token: #{token} (save this - you won't see it again!)"
        redirect_to admin_api_token_path(@api_token)
      else
        @api_token.errors.add(:base, 'Failed to generate token')
        render :new
      end
    end
    
    private
    
    def permitted_params
      params.permit(api_token: [:name, :user_id, :tenant_id, :expires_at])
    end
  end

  # Form  
  form do |f|
    f.semantic_errors
    f.inputs 'API Token Details' do
      f.input :name, required: true
      f.input :user, as: :select, collection: User.all.map { |u| [u.full_name, u.id] }, required: true
      f.input :tenant, as: :select, collection: Tenant.all.map { |t| [t.name, t.id] }, required: true
      f.input :expires_at, as: :datetime_select, hint: 'Leave blank for no expiration'
    end
    f.actions
  end

  # Custom action to revoke token
  member_action :revoke, method: :post do
    resource.revoke!
    redirect_to admin_api_token_path(resource), notice: 'API Token has been revoked'
  end
end
