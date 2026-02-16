# frozen_string_literal: true

require "net/http"
require "json"
require "uri"

module Creem
  class Client
    class ApiError < StandardError; end

    BASE_URL = ENV.fetch("CREEM_API_BASE", "https://api.creem.io/v1")
    API_KEY = ENV.fetch("CREEM_API_KEY", "")

    def create_checkout(product_id:, success_url:, metadata: {})
      post("/checkouts", {
        product_id: product_id,
        success_url: success_url,
        metadata: metadata
      }.compact)
    end

    def get_subscription(subscription_id)
      get("/subscriptions?subscription_id=#{subscription_id}")
    end

    def cancel_subscription(subscription_id)
      post("/subscriptions/cancel", { subscription_id: subscription_id })
    end

    private

    def base_url
      BASE_URL.chomp("/")
    end

    def get(path)
      uri = URI("#{base_url}#{path}")
      req = Net::HTTP::Get.new(uri)
      req["x-api-key"] = API_KEY
      req["Content-Type"] = "application/json"
      execute(uri, req)
    end

    def post(path, body)
      uri = URI("#{base_url}#{path}")
      req = Net::HTTP::Post.new(uri)
      req["x-api-key"] = API_KEY
      req["Content-Type"] = "application/json"
      req.body = body.to_json
      execute(uri, req)
    end

    def execute(uri, req)
      http = Net::HTTP.new(uri.host, uri.port)
      http.use_ssl = uri.scheme == "https"
      http.open_timeout = 10
      http.read_timeout = 30

      response = http.request(req)

      unless response.is_a?(Net::HTTPSuccess)
        Rails.logger.error("[Creem] API error #{response.code}: #{response.body}")
        raise ApiError, "Creem API error: #{response.code} - #{response.body}"
      end

      return {} if response.body.nil? || response.body.strip.empty?
      JSON.parse(response.body)
    rescue JSON::ParserError => e
      Rails.logger.error("[Creem] JSON parse error: #{e.message}")
      raise ApiError, "Invalid JSON response from Creem"
    end
  end
end
