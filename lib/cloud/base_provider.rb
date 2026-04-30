# frozen_string_literal: true

require "json"
require "net/http"
require "socket"
require "timeout"
require "uri"

module StackOrchestrator
  module Cloud
    class BaseProvider
      attr_reader :config

      def initialize(config)
        @config = config
      end

      def create_server(name:, size:, region:, ssh_public_key:)
        raise NotImplementedError
      end

      def destroy_server(instance_id)
        raise NotImplementedError
      end

      def server_status(instance_id)
        raise NotImplementedError
      end

      def wait_for_ready(public_ip, timeout: 300)
        deadline = Time.now + timeout
        while Time.now < deadline
          begin
            Socket.tcp(public_ip, 22, connect_timeout: 5, &:close)
            return true
          rescue Errno::ECONNREFUSED, Errno::ETIMEDOUT, Errno::EHOSTUNREACH, SocketError, IOError
            sleep 10
          end
        end
        false
      end

      private

      def json_request(method, url, headers: {}, body: nil)
        uri = URI(url)
        http = Net::HTTP.new(uri.host, uri.port)
        http.use_ssl = uri.scheme == "https"
        request = case method.to_s.downcase
                  when "get" then Net::HTTP::Get.new(uri)
                  when "post" then Net::HTTP::Post.new(uri)
                  when "delete" then Net::HTTP::Delete.new(uri)
                  else raise "Unsupported HTTP method: #{method}"
                  end
        headers.each { |k, v| request[k] = v }
        request.body = JSON.dump(body) if body
        response = http.request(request)
        raise "HTTP #{response.code}: #{response.body}" unless response.is_a?(Net::HTTPSuccess) || response.is_a?(Net::HTTPNoContent)

        response.body.to_s.empty? ? {} : JSON.parse(response.body)
      end
    end
  end
end
