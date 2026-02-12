# frozen_string_literal: true

module Admin
  class CloudProvidersController < ApplicationController
    before_action :require_admin!
    before_action :set_cloud_provider, only: [:show, :edit, :update, :destroy]

    def index
      @cloud_providers = current_tenant.cloud_providers.order(created_at: :desc)
    end

    def new
      @cloud_provider = current_tenant.cloud_providers.build
    end

    def create
      @cloud_provider = current_tenant.cloud_providers.build(cloud_provider_params)

      if @cloud_provider.save
        redirect_to admin_cloud_providers_path, notice: "Cloud provider created."
      else
        render :new, status: :unprocessable_entity
      end
    end

    def show; end

    def edit; end

    def update
      if @cloud_provider.update(cloud_provider_params)
        redirect_to admin_cloud_providers_path, notice: "Cloud provider updated."
      else
        render :edit, status: :unprocessable_entity
      end
    end

    def destroy
      if @cloud_provider.workers.active.any?
        redirect_to admin_cloud_providers_path, alert: "Cannot delete provider with active workers."
      else
        @cloud_provider.destroy
        redirect_to admin_cloud_providers_path, notice: "Cloud provider deleted."
      end
    end

    private

    def set_cloud_provider
      @cloud_provider = current_tenant.cloud_providers.find(params[:id])
    end

    def cloud_provider_params
      params.require(:cloud_provider).permit(:name, :provider_type, :api_credentials, :region, :default_size, :active, config: {})
    end

    def require_admin!
      redirect_to root_path, alert: "Not authorized" unless current_user&.admin?
    end
  end
end
