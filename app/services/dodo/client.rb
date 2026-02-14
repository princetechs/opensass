# frozen_string_literal: true

module Dodo
  class Client
    BASE_URL = ENV.fetch("DODO_API_BASE", "https://test.dodopayments.com")
    API_KEY  = ENV.fetch("DODO_API_KEY", "")

    class ApiError < StandardError; end

    def fetch_product(product_id)
      get("/products/#{product_id}")
    end

    def create_subscription(product_id:, customer_name:, customer_email:, metadata: {}, return_url:)
      body = {
        billing: { city: "NA", country: "US", state: "NA", street: "NA", zipcode: "00000" },
        customer: { name: customer_name, email: customer_email },
        product_id: product_id,
        quantity: 1,
        payment_link: true,
        return_url: return_url,
        metadata: metadata
      }
      post("/subscriptions", body)
    end

    def cancel_subscription(subscription_id)
      # PATCH subscription to cancel at next billing date
      uri = URI("#{BASE_URL}/subscriptions/#{subscription_id}")
      req = Net::HTTP::Patch.new(uri)
      req["Authorization"] = "Bearer #{API_KEY}"
      req["Content-Type"] = "application/json"
      req.body = { status: "cancelled" }.to_json
      execute(uri, req)
    end

    def reactivate_subscription(subscription_id)
      uri = URI("#{BASE_URL}/subscriptions/#{subscription_id}")
      req = Net::HTTP::Patch.new(uri)
      req["Authorization"] = "Bearer #{API_KEY}"
      req["Content-Type"] = "application/json"
      req.body = { status: "active" }.to_json
      execute(uri, req)
    end

    private

    def get(path)
      uri = URI("#{BASE_URL}#{path}")
      req = Net::HTTP::Get.new(uri)
      req["Authorization"] = "Bearer #{API_KEY}"
      req["Content-Type"] = "application/json"
      execute(uri, req)
    end

    def post(path, body)
      uri = URI("#{BASE_URL}#{path}")
      req = Net::HTTP::Post.new(uri)
      req["Authorization"] = "Bearer #{API_KEY}"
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
        Rails.logger.error("[Dodo] API error #{response.code}: #{response.body}")
        raise ApiError, "Dodo API error: #{response.code} - #{response.body}"
      end

      JSON.parse(response.body)
    rescue JSON::ParserError => e
      Rails.logger.error("[Dodo] JSON parse error: #{e.message}")
      raise ApiError, "Invalid JSON response from Dodo"
    end
  end
end
