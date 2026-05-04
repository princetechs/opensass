# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Task 037: ActiveAdmin Forms', type: :request do
  let!(:admin_user) { create(:admin_user) }
  let!(:tenant) { create(:tenant) }
  let!(:user) { create(:user) }
  let!(:project) { create(:project, tenant: tenant, created_by: user) }
  
  before do
    sign_in admin_user, scope: :admin_user
  end

  describe 'Admin index pages' do
    it 'loads admin users index' do
      get '/admin/admin_users'
      expect(response).to have_http_status(200)
    end

    it 'loads api tokens index' do
      get '/admin/api_tokens'
      expect(response).to have_http_status(200)
    end

    it 'loads containers index' do
      get '/admin/containers'
      expect(response).to have_http_status(200)
    end

    it 'loads llm configs index' do
      get '/admin/llm_configs'
      expect(response).to have_http_status(200)
    end

    it 'loads memberships index' do
      get '/admin/memberships'
      expect(response).to have_http_status(200)
    end

    it 'loads posts index' do
      get '/admin/posts'
      expect(response).to have_http_status(200)
    end

    it 'loads projects index' do
      get '/admin/projects'
      expect(response).to have_http_status(200)
    end

    it 'loads tenants index' do
      get '/admin/tenants'
      expect(response).to have_http_status(200)
    end

    it 'loads users index' do
      get '/admin/users'
      expect(response).to have_http_status(200)
    end

    it 'loads user api keys index' do
      get '/admin/user_api_keys'
      expect(response).to have_http_status(200)
    end
  end

  describe 'Admin new pages' do
    it 'loads admin users new form' do
      get '/admin/admin_users/new'
      expect(response).to have_http_status(200)
      expect(response.body).to include('New Admin User')
    end

    it 'loads api tokens new form' do
      get '/admin/api_tokens/new'
      expect(response).to have_http_status(200)
      expect(response.body).to include('New Api Token')
    end

    it 'does not allow containers new form (disabled)' do
      get '/admin/containers/new'
      expect(response).to have_http_status(404)
    end

    it 'loads llm configs new form' do
      get '/admin/llm_configs/new'
      expect(response).to have_http_status(200)
      expect(response.body).to include('New Llm Config')
    end

    it 'loads memberships new form' do
      get '/admin/memberships/new'
      expect(response).to have_http_status(200)
      expect(response.body).to include('New Membership')
    end

    it 'loads posts new form' do
      get '/admin/posts/new'
      expect(response).to have_http_status(200)
      expect(response.body).to include('New Post')
    end

    it 'loads projects new form' do
      get '/admin/projects/new'
      expect(response).to have_http_status(200)
      expect(response.body).to include('New Project')
    end

    it 'loads tenants new form' do
      get '/admin/tenants/new'
      expect(response).to have_http_status(200)
      expect(response.body).to include('New Tenant')
    end

    it 'loads users new form' do
      get '/admin/users/new'
      expect(response).to have_http_status(200)
      expect(response.body).to include('New User')
    end

    it 'loads user api keys new form' do
      get '/admin/user_api_keys/new'
      expect(response).to have_http_status(200)
      expect(response.body).to include('New User Api Key')
    end
  end

  describe 'Creating records via admin forms' do
    context 'AdminUser creation' do
      it 'creates admin user successfully' do
        expect {
          post '/admin/admin_users', params: {
            admin_user: {
              email: 'newadmin@example.com',
              password: 'password123',
              password_confirmation: 'password123'
            }
          }
        }.to change(AdminUser, :count).by(1)
        
        expect(response).to redirect_to(admin_admin_user_path(AdminUser.last))
      end
    end

    context 'ApiToken creation' do
      it 'creates api token successfully using custom generate method' do
        expect {
          post '/admin/api_tokens', params: {
            api_token: {
              name: 'Test Token',
              user_id: user.id,
              tenant_id: tenant.id
            }
          }
        }.to change(ApiToken, :count).by(1)
        
        expect(response).to redirect_to(admin_api_token_path(ApiToken.last))
        expect(flash[:notice]).to include('API Token created successfully')
      end
    end

    context 'Project creation' do
      it 'creates project successfully without status field' do
        expect {
          post '/admin/projects', params: {
            project: {
              name: 'Test Project',
              description: 'A test project',
              tenant_id: tenant.id,
              created_by_id: user.id,
              server_plan: 'standard'
            }
          }
        }.to change(Project, :count).by(1)
        
        project = Project.last
        expect(['pending_payment', 'pending']).to include(project.status) # AASM state (factory may override initial state)
        expect(project.server_plan).to eq('standard')
      end
    end

    context 'Tenant creation' do
      it 'creates tenant successfully' do
        expect {
          post '/admin/tenants', params: {
            tenant: {
              name: 'Test Tenant',
              subdomain: 'testco',
              plan: 'free',
              active: true
            }
          }
        }.to change(Tenant, :count).by(1)
        
        expect(response).to redirect_to(admin_tenant_path(Tenant.last))
      end
    end

    context 'User creation' do
      it 'creates user successfully' do
        expect {
          post '/admin/users', params: {
            user: {
              email: 'testuser@example.com',
              password: 'password123',
              password_confirmation: 'password123',
              first_name: 'Test',
              last_name: 'User',
              admin: false
            }
          }
        }.to change(User, :count).by(1)
        
        expect(response).to redirect_to(admin_user_path(User.last))
      end
    end

    context 'Membership creation' do
      it 'creates membership successfully' do
        expect {
          post '/admin/memberships', params: {
            membership: {
              user_id: user.id,
              tenant_id: tenant.id,
              role: 'member'
            }
          }
        }.to change(Membership, :count).by(1)
        
        expect(response).to redirect_to(admin_membership_path(Membership.last))
      end
    end

    context 'Post creation' do
      it 'creates post successfully' do
        expect {
          post '/admin/posts', params: {
            post: {
              title: 'Test Post',
              body: 'This is a test post content.',
              author_name: 'Test Author',
              meta_description: 'A test post'
            }
          }
        }.to change(Post, :count).by(1)
        
        post_record = Post.last
        expect(post_record.slug).to eq('test-post') # Auto-generated
        expect(response).to redirect_to(admin_post_path(post_record))
      end
    end

    context 'UserApiKey creation' do
      it 'creates user api key successfully' do
        expect {
          post '/admin/user_api_keys', params: {
            user_api_key: {
              user_id: user.id,
              provider: 'openai',
              name: 'Test API Key',
              api_key: 'test-api-key-12345',
              enabled: true
            }
          }
        }.to change(UserApiKey, :count).by(1)
        
        api_key = UserApiKey.last
        expect(api_key.masked_key).to include('test-api') # Encrypted but masked properly
        expect(response).to redirect_to(admin_user_api_key_path(api_key))
      end
    end

    context 'LlmConfig creation' do
      it 'creates llm config successfully' do
        expect {
          post '/admin/llm_configs', params: {
            llm_config: {
              project_id: project.id,
              provider: 'openai',
              llm_model: 'gpt-4',
              api_key: 'test-llm-key-12345',
              enabled: true,
              is_primary: true
            }
          }
        }.to change(LlmConfig, :count).by(1)
        
        config = LlmConfig.last
        expect(config.has_api_key?).to be true
        expect(response).to redirect_to(admin_llm_config_path(config))
      end
    end
  end

  describe 'Form validation errors display properly' do
    it 'shows validation errors for invalid tenant' do
      post '/admin/tenants', params: {
        tenant: {
          name: '', # Required field missing
          subdomain: '1invalid', # Invalid format
          plan: 'invalid_plan' # Invalid plan
        }
      }
      
      expect(response).to have_http_status(422) # Unprocessable Entity for validation errors
      expect(response.body).to include('error') # Contains validation errors
    end

    it 'shows validation errors for invalid user' do
      post '/admin/users', params: {
        user: {
          email: 'invalid-email', # Invalid email format
          first_name: '', # Required field missing
          password: '123', # Too short
          password_confirmation: '456' # Doesn't match
        }
      }
      
      expect(response).to have_http_status(422) # Unprocessable Entity for validation errors
      expect(response.body).to include('error') # Contains validation errors
    end
  end
end