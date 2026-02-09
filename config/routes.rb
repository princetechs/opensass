# frozen_string_literal: true

Rails.application.routes.draw do
  devise_for :admin_users, ActiveAdmin::Devise.config
  ActiveAdmin.routes(self)
  devise_for :users

  # Subscriptions
  resources :subscriptions, only: [:new, :create] do
    collection do
      post :start_trial
      get :success
      get :cancel
    end
  end

  # Payment webhooks
  namespace :webhooks do
    post 'dodo_payments', to: 'dodo_payments#create'
  end

  # Dashboard
  # Dashboard
  get "dashboard", to: "dashboard#index", as: :dashboard
  root "pages#home"
  resources :tenants, only: [ :new, :create ]

  # Settings
  resources :user_api_keys, path: "settings/api-keys"

  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  # Projects
  resources :projects do
    resources :containers, only: [ :show ] do
      member do
        post :start
        post :stop
        post :restart
        post :reconfigure
      end
    end
    resources :llm_configs, only: [ :index, :new, :create, :edit, :update, :destroy ]
  end

  # API namespace
  namespace :api do
    namespace :v1 do
      resources :projects, only: [ :index, :show, :create, :update, :destroy ] do
        resources :containers, only: [ :show ] do
          member do
            post :start
            post :stop
            post :restart
            post :reconfigure
            get :logs
          end
        end
        resources :llm_configs, only: [ :index, :create, :update, :destroy ]
      end
    end
  end

  # Health check
  get "up" => "rails/health#show", as: :rails_health_check
end
