# frozen_string_literal: true

Rails.application.routes.draw do
  devise_for :admin_users, ActiveAdmin::Devise.config
  ActiveAdmin.routes(self)
  devise_for :users, controllers: {
    omniauth_callbacks: "users/omniauth_callbacks",
    registrations: "users/registrations"
  }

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
    post "creem", to: "creem#create"
  end

  # Dashboard
  # Dashboard
  get "dashboard", to: "dashboard#index", as: :dashboard
  root "pages#home"
  get "privacy", to: "pages#privacy"
  get "terms", to: "pages#terms"
  get "refund", to: "pages#refund"
  resources :tenants, only: [ :new, :create ]

  # Settings
  resources :user_api_keys, path: "settings/api-keys"

  mount LetterOpenerWeb::Engine, at: "/letter_opener" if Rails.env.development?

  # (Creem webhook registered above)

  # Projects
  resources :projects do
    member do
      post :checkout
      post :cancel_subscription
      post :reactivate_subscription
      patch :update_settings
    end
    resources :containers, only: [ :show ] do
      member do
        post :start
        post :stop
        post :restart
        post :reconfigure
      end
    end
    resources :pairings, only: [ :index ] do
      member do
        post :approve
        delete :revoke
      end
    end
    resources :llm_configs, only: [ :index, :new, :create, :edit, :update, :destroy ]
  end

  # Admin
  namespace :admin do
    resources :cloud_providers
    resources :workers, only: [:index, :show, :destroy]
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

  # Blog
  get "blog", to: "blog#index"
  get "blog/feed.xml", to: "blog#feed", defaults: { format: "xml" }
  get "blog/:slug", to: "blog#show", as: :blog_post
  get "blog/:slug/og.png", to: "og_images#show", as: :blog_post_og_image

  # Health check
  get "up" => "rails/health#show", as: :rails_health_check
end
