# frozen_string_literal: true

class ProjectsController < BaseController
  before_action :set_project, only: [ :show, :edit, :update, :destroy, :checkout, :cancel_subscription, :reactivate_subscription, :update_settings ]

  def index
    @projects = current_tenant.projects.includes(:container).order(created_at: :desc)
  end

  def show
    sync_orchestrator_state_if_needed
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

    # Store channel tokens in settings
    settings = @project.settings || {}
    settings["telegram_bot_token"] = params[:telegram_bot_token] if params[:telegram_bot_token].present?
    settings["discord_bot_token"] = params[:discord_bot_token] if params[:discord_bot_token].present?
    settings["telegram_allowed_users"] = params[:telegram_allowed_users] if params[:telegram_allowed_users].present?
    settings["discord_allowed_users"] = params[:discord_allowed_users] if params[:discord_allowed_users].present?
    @project.settings = settings

    if @project.save
      # Store API key if user brought their own (not platform)
      if params[:api_key_provider].present? && params[:api_key_provider] != "platform" && params[:api_key_value].present?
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

      # Mark if using platform API credits
      if params[:api_key_provider] == "platform" || params[:api_key_value].blank?
        @project.settings = (@project.settings || {}).merge("using_platform_api" => true)
        @project.save
      end

      # Create Creem checkout session
      begin
        creem = Creem::Client.new
        result = creem.create_checkout(
          product_id: @project.creem_product_id,
          success_url: "https://#{ENV.fetch('APP_DOMAIN', '1mins.in')}/projects/#{@project.id}",
          metadata: { user_id: current_user.id.to_s, project_id: @project.id.to_s, tenant_id: @project.tenant_id.to_s }
        )

        @project.update(checkout_session_id: result["id"])

        checkout_url = result["checkout_url"] || result["url"]
        if checkout_url
          redirect_to checkout_url, allow_other_host: true
          return
        end
      rescue Creem::Client::ApiError => e
        Rails.logger.error("[Projects] Creem checkout failed: #{e.message}")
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
      creem = Creem::Client.new
      result = creem.create_checkout(
        product_id: @project.creem_product_id,
        success_url: "https://#{ENV.fetch('APP_DOMAIN', '1mins.in')}/projects/#{@project.id}",
        metadata: { user_id: current_user.id.to_s, project_id: @project.id.to_s, tenant_id: @project.tenant_id.to_s }
      )

      @project.update(
        checkout_session_id: result["id"],
        subscription_id: result["id"]
      )

      checkout_url = result["checkout_url"] || result["url"]
      if checkout_url
        redirect_to checkout_url, allow_other_host: true
        return
      end
    rescue Creem::Client::ApiError => e
      Rails.logger.error("[Projects] Creem checkout failed: #{e.message}")
    end

    redirect_to @project, alert: "Could not create checkout session. Please try again."
  end

  def cancel_subscription
    unless @project.subscription_status == "active" || @project.subscription_status.nil?
      redirect_to @project, alert: "Subscription is already cancelled."
      return
    end

    @project.update!(subscription_status: "cancelled")

    # Call Creem API to cancel subscription if subscription_id present
    if @project.subscription_id.present?
      begin
        creem = Creem::Client.new
        creem.cancel_subscription(@project.subscription_id)
      rescue => e
        Rails.logger.error("[Projects] Creem cancellation failed: #{e.message}")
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
    result = Projects::SettingsUpdater.call(
      project: @project,
      current_user: current_user,
      settings_params: settings_params
    )

    if result.success?
      if @project.orchestrator_managed?
        begin
          Orchestrator::Client.new.reconfigure_deployment(@project.orchestrator_deployment_id, project: @project, user: current_user)
          redirect_to @project, notice: "Settings updated. Orchestrator reconfiguration requested."
        rescue Orchestrator::Client::Error => e
          redirect_to @project, alert: "Settings saved, but orchestrator reconfiguration failed: #{e.message}"
        end
      elsif @project.container&.status == "running"
        Containers::ConfigUpdater.call(project: @project)
        Containers::NginxUpdater.call
        redirect_to @project, notice: "Settings updated and container restarted."
      else
        redirect_to @project, notice: "Settings saved. Changes will apply on next start."
      end
    else
      redirect_to @project, alert: result.errors.join(", ")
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
    if @project.orchestrator_managed?
      begin
        Orchestrator::Client.new.destroy_deployment(@project.orchestrator_deployment_id)
      rescue Orchestrator::Client::Error => e
        redirect_to @project, alert: "Could not destroy deployment: #{e.message}"
        return
      end
    else
      Containers::Destroyer.call(container: @project.container) if @project.container
    end

    @project.destroy
    redirect_to projects_path, notice: "Project deleted."
  end

  private

  def sync_orchestrator_state_if_needed
    return unless @project.orchestrator_managed?

    Orchestrator::StateSync.call(project: @project)
  rescue Orchestrator::Client::Error => e
    Rails.logger.warn("[ProjectsController] Orchestrator sync failed for project #{@project.id}: #{e.message}")
  end

  def set_project
    @project = current_tenant.projects.find(params[:id])
  end

  def project_params
    params.require(:project).permit(:name, :description, :server_plan, :agent_stack)
  end

  def settings_params
    params.permit(:api_key_provider, :api_key_value, :telegram_bot_token, :discord_bot_token, :telegram_allowed_users, :discord_allowed_users, :webchat_enabled)
  end
end
