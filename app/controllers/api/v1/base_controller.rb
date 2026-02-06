# frozen_string_literal: true

module Api
  module V1
    class BaseController < ActionController::API
      include ActionController::HttpAuthentication::Token::ControllerMethods

      before_action :authenticate_api_token!

      rescue_from ActiveRecord::RecordNotFound, with: :not_found
      rescue_from ActiveRecord::RecordInvalid, with: :unprocessable_entity

      private

      def authenticate_api_token!
        authenticate_with_http_token do |token, _options|
          @api_token = ApiToken.find_by_token(token)
          return render_unauthorized unless @api_token&.valid_for_use?

          @api_token.touch_last_used!
          @current_user = @api_token.user
          @current_tenant = @api_token.tenant
          true
        end || render_unauthorized
      end

      def current_user
        @current_user
      end

      def current_tenant
        @current_tenant
      end

      def render_unauthorized
        render json: { error: "Unauthorized" }, status: :unauthorized
      end

      def not_found
        render json: { error: "Not found" }, status: :not_found
      end

      def unprocessable_entity(exception)
        render json: { error: exception.message }, status: :unprocessable_entity
      end
    end
  end
end
