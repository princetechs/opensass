# frozen_string_literal: true

class UserApiKeysController < ApplicationController
  before_action :authenticate_user!
  before_action :set_api_key, only: [ :edit, :update, :destroy ]

  def index
    @api_keys = current_user.user_api_keys.order(:provider)
  end

  def new
    @api_key = current_user.user_api_keys.new
  end

  def create
    @api_key = current_user.user_api_keys.new(api_key_params)

    if @api_key.save
      redirect_to user_api_keys_path, notice: "API key added successfully"
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @api_key.update(api_key_params)
      redirect_to user_api_keys_path, notice: "API key updated successfully"
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @api_key.destroy
    redirect_to user_api_keys_path, notice: "API key removed"
  end

  private

  def set_api_key
    @api_key = current_user.user_api_keys.find(params[:id])
  end

  def api_key_params
    permitted = params.require(:user_api_key).permit(:provider, :api_key, :name, :enabled)
    # Remove blank api_key on update to keep existing key
    permitted.delete(:api_key) if permitted[:api_key].blank? && @api_key&.persisted?
    permitted
  end
end
