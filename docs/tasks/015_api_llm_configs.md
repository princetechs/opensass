# Task 015: API - LLM Config Controller

## Objective
Create API endpoints for LLM configuration management.

## Prerequisites
- Task 005, Task 013 completed

## Steps

### 1. Create controller (`app/controllers/api/v1/llm_configs_controller.rb`)
```ruby
module Api
  module V1
    class LlmConfigsController < BaseController
      before_action :set_project
      before_action :set_config, only: [:update, :destroy]

      def index
        configs = @project.llm_configs
        render_success(configs.map { |c| config_json(c) })
      end

      def create
        config = @project.llm_configs.build(config_params)

        if config.save
          render_success(config_json(config), status: :created)
        else
          render_error(config.errors.full_messages)
        end
      end

      def update
        if @config.update(config_params)
          render_success(config_json(@config))
        else
          render_error(@config.errors.full_messages)
        end
      end

      def destroy
        @config.destroy
        render_success({ deleted: true })
      end

      private

      def set_project
        @project = current_tenant.projects.find(params[:project_id])
      end

      def set_config
        @config = @project.llm_configs.find(params[:id])
      end

      def config_params
        params.require(:llm_config).permit(:provider, :api_key, :model_name, :is_primary, :enabled)
      end

      def config_json(config)
        {
          id: config.id,
          provider: config.provider,
          model_name: config.model_name,
          is_primary: config.is_primary,
          enabled: config.enabled,
          has_api_key: config.api_key.present?
        }
      end
    end
  end
end
```

### 2. Add routes
```ruby
namespace :api do
  namespace :v1 do
    resources :projects do
      resources :llm_configs, only: [:index, :create, :update, :destroy]
    end
  end
end
```

## Test Cases (`spec/tasks/task_015_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 015: API LLM Configs', type: :request do
  let(:user) { create(:user) }
  let(:tenant) { create(:tenant) }
  let!(:membership) { create(:membership, user: user, tenant: tenant) }
  let(:token) { ApiToken.generate(user: user, tenant: tenant, name: 'Test').last }
  let(:headers) { { 'Authorization' => "Bearer #{token}" } }
  let(:project) { create(:project, tenant: tenant, created_by: user) }

  describe 'GET /api/v1/projects/:id/llm_configs' do
    it 'returns configs' do
      create(:llm_config, project: project, provider: 'openai')
      get "/api/v1/projects/#{project.id}/llm_configs", headers: headers

      json = JSON.parse(response.body)
      expect(json['success']).to be true
      expect(json['data'].first['provider']).to eq('openai')
    end
  end

  describe 'POST /api/v1/projects/:id/llm_configs' do
    let(:params) do
      {
        llm_config: {
          provider: 'anthropic',
          api_key: 'sk-ant-test',
          model_name: 'claude-3'
        }
      }
    end

    it 'creates config' do
      expect {
        post "/api/v1/projects/#{project.id}/llm_configs",
             params: params, headers: headers
      }.to change(LlmConfig, :count).by(1)

      expect(response).to have_http_status(:created)
    end

    it 'does not expose api_key' do
      post "/api/v1/projects/#{project.id}/llm_configs",
           params: params, headers: headers

      json = JSON.parse(response.body)
      expect(json['data']).not_to have_key('api_key')
      expect(json['data']['has_api_key']).to be true
    end
  end

  describe 'PATCH /api/v1/projects/:id/llm_configs/:config_id' do
    let!(:config) { create(:llm_config, project: project) }

    it 'updates config' do
      patch "/api/v1/projects/#{project.id}/llm_configs/#{config.id}",
            params: { llm_config: { model_name: 'gpt-4o-mini' } },
            headers: headers

      expect(config.reload.model_name).to eq('gpt-4o-mini')
    end
  end

  describe 'DELETE /api/v1/projects/:id/llm_configs/:config_id' do
    let!(:config) { create(:llm_config, project: project) }

    it 'deletes config' do
      expect {
        delete "/api/v1/projects/#{project.id}/llm_configs/#{config.id}",
               headers: headers
      }.to change(LlmConfig, :count).by(-1)
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_015_spec.rb
```
✅ All tests pass
