# frozen_string_literal: true

require "net/http"
require "json"
require "uri"

module Polar
  class Client
    class ApiError < StandardError; end

    BASE_URL = ENV.fetch("POLAR_API_BASE", "https://api.polar.sh/v1")
    ACCESS_TOKEN = ENV.fetch("POLAR_ACCESS_TOKEN", "")

    def create_checkout(product_id:, customer_email:, customer_name:, success_url:, metadata: {})
      post("/v1/checkouts/custom/", {
        product_id: product_id,
        product_price_id: nil,
        customer_email: customer_email,
        customer_name: customer_name,
        success_url: success_url,
        metadata: metadata
      }.compact)
    end

    def get_subscription(subscription_id)
      get("/v1/subscriptions/#{subscription_id}")
    end

    def cancel_subscription(subscription_id)
      delete("/v1/subscriptions/#{subscription_id}")
    end

    private

    def base_url
      # Strip /v1 suffix if present since paths already include it
      BASE_URL.chomp("/v1").chomp("/")
    end

    def get(path)
      uri = URI("#{base_url}#{path}")
      req = Net::HTTP::Get.new(uri)
      req["Authorization"] = "Bearer #{ACCESS_TOKEN}"
      req["Content-Type"] = "application/json"
      execute(uri, req)
    end

    def post(path, body)
      uri = URI("#{base_url}#{path}")
      req = Net::HTTP::Post.new(uri)
      req["Authorization"] = "Bearer #{ACCESS_TOKEN}"
      req["Content-Type"] = "application/json"
      req.body = body.to_json
      execute(uri, req)
    end

    def delete(path)
      uri = URI("#{base_url}#{path}")
      req = Net::HTTP::Delete.new(uri)
      req["Authorization"] = "Bearer #{ACCESS_TOKEN}"
      req["Content-Type"] = "application/json"
      execute(uri, req)
    end

    def execute(uri, req)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = 10
      http.read_timeout = 30

      response = http.request(req)

      unless response.is_a?(Net::HTTPSuccess)
        Rails.logger.error("[Polar] API error #{response.code}: #{response.body}")
        raise ApiError, "Polar API error: #{response.code} - #{response.body}"
      end

      return {} if response.body.nil? || response.body.strip.empty?
      JSON.parse(response.body)
    rescue JSON::ParserError => e
      Rails.logger.error("[Polar] JSON parse error: #{e.message}")
      raise ApiError, "Invalid JSON response from Polar"
    end
  end
end
