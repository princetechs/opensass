# frozen_string_literal: true

class ProjectsController < BaseController
  before_action :set_project, only: [ :show, :edit, :update, :destroy, :checkout, :cancel_subscription, :reactivate_subscription, :update_settings ]

  def index
    @projects = current_tenant.projects.includes(:container).order(created_at: :desc)
  end

  def show
    @container = @project.container
    @llm_configs = @project.llm_configs
  end

  def new
    @project = current_tenant.projects.build
    @server_plans = ServerPlan.for_subscribers

    # Intent detection: pre-warm a server if no capacity available
    IntentDetectionJob.perform_later(current_user.id)
  end

  def create
    @project = current_tenant.projects.build(project_params)
    @project.created_by = current_user
    @project.status = "pending_payment"

    # Auto-set region from plan
    plan = ServerPlan.find(@project.server_plan)
    @project.server_region = plan&.default_region if plan

    # Store telegram bot token in settings
    if params[:telegram_bot_token].present?
      @project.settings = (@project.settings || {}).merge("telegram_bot_token" => params[:telegram_bot_token])
    end

    if @project.save
      # Create UserApiKey if provided
      if params[:api_key_provider].present? && params[:api_key_value].present?
        current_user.user_api_keys.find_or_initialize_by(provider: params[:api_key_provider]).tap do |key|
          key.api_key = params[:api_key_value]
          key.enabled = true
          key.save
        end

        @project.llm_configs.create(
          provider: params[:api_key_provider],
          api_key: params[:api_key_value],
          is_primary: true,
          enabled: true
        )
      end

      # Create Dodo checkout session
      begin
        dodo = Dodo::Client.new
        result = dodo.create_subscription(
          product_id: @project.dodo_product_id,
          customer_name: current_user.full_name.presence || current_user.email.split("@").first,
          customer_email: current_user.email,
          metadata: { project_id: @project.id.to_s, tenant_id: @project.tenant_id.to_s },
          return_url: "https://#{ENV.fetch('APP_DOMAIN', '1mins.in')}/projects/#{@project.id}"
        )

        @project.update(checkout_session_id: result["subscription_id"])

        if result["payment_link"]
          redirect_to result["payment_link"], allow_other_host: true
          return
        end
      rescue Dodo::Client::ApiError => e
        Rails.logger.error("[Projects] Dodo checkout failed: #{e.message}")
        # Fall through to project page — user can retry
      end

      redirect_to @project, notice: "Project created. Complete payment to start provisioning."
    else
      @server_plans = ServerPlan.for_subscribers
      render :new, status: :unprocessable_entity
    end
  end

  def checkout
    begin
      dodo = Dodo::Client.new
      result = dodo.create_subscription(
        product_id: @project.dodo_product_id,
        customer_name: current_user.full_name.presence || current_user.email.split("@").first,
        customer_email: current_user.email,
        metadata: { project_id: @project.id.to_s, tenant_id: @project.tenant_id.to_s },
        return_url: "https://#{ENV.fetch('APP_DOMAIN', '1mins.in')}/projects/#{@project.id}"
      )

      @project.update(
        checkout_session_id: result["subscription_id"],
        subscription_id: result["subscription_id"]
      )

      if result["payment_link"]
        redirect_to result["payment_link"], allow_other_host: true
        return
      end
    rescue Dodo::Client::ApiError => e
      Rails.logger.error("[Projects] Dodo checkout failed: #{e.message}")
    end

    redirect_to @project, alert: "Could not create checkout session. Please try again."
  end

  def cancel_subscription
    unless @project.subscription_status == "active" || @project.subscription_status.nil?
      redirect_to @project, alert: "Subscription is already cancelled."
      return
    end

    @project.update!(subscription_status: "cancelled")

    # Call Dodo API to cancel subscription if subscription_id present
    if @project.subscription_id.present?
      begin
        dodo = Dodo::Client.new
        dodo.cancel_subscription(@project.subscription_id)
      rescue => e
        Rails.logger.error("[Projects] Dodo cancellation failed: #{e.message}")
        # Continue — local cancel still applies
      end
    end

    redirect_to @project, notice: "Subscription cancelled. You'll have access until the end of your billing period."
  end

  def reactivate_subscription
    unless @project.subscription_status == "cancelled"
      redirect_to @project, alert: "Subscription is not cancelled."
      return
    end

    @project.update!(subscription_status: "active")

    redirect_to @project, notice: "Subscription reactivated successfully."
  end

  def update_settings
    changed = false

    # Update API key
    if params[:api_key_value].present?
      provider = params[:api_key_provider].presence || "anthropic_subscription"
      user = @project.created_by || current_user
      key = user.user_api_keys.find_or_initialize_by(provider: provider)
      key.api_key = params[:api_key_value]
      key.enabled = true
      key.save!
      changed = true
    end

    # Update Telegram bot token
    if params[:telegram_bot_token].present?
      @project.settings = (@project.settings || {}).merge("telegram_bot_token" => params[:telegram_bot_token])
      @project.save!
      changed = true
    end

    # Toggle webchat
    if params[:webchat_enabled].present?
      webchat_on = params[:webchat_enabled] == "1"
      @project.settings = (@project.settings || {}).merge("webchat_enabled" => webchat_on)
      @project.save!
      changed = true
    end

    if changed && @project.container&.status == "running"
      Containers::ConfigUpdater.call(project: @project)
      redirect_to @project, notice: "Settings updated and container restarted."
    elsif changed
      redirect_to @project, notice: "Settings saved. Changes will apply on next start."
    else
      redirect_to @project, alert: "No changes provided."
    end
  end

  def edit; end

  def update
    if @project.update(project_params)
      redirect_to @project, notice: "Project updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    Containers::Destroyer.call(container: @project.container) if @project.container
    @project.destroy
    redirect_to projects_path, notice: "Project deleted."
  end

  private

  def set_project
    @project = current_tenant.projects.find(params[:id])
  end

  def project_params
    params.require(:project).permit(:name, :description, :server_plan)
  end
end
