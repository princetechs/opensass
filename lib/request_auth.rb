# frozen_string_literal: true

module StackOrchestrator
  module RequestAuth
    module_function

    def authorized?(env)
      expected = ENV["ORCHESTRATOR_API_TOKEN"]
      return true if expected.nil? || expected.empty?

      header = env["HTTP_AUTHORIZATION"].to_s
      token = header.start_with?("Bearer ") ? header.delete_prefix("Bearer ") : nil
      secure_compare(token.to_s, expected.to_s)
    end

    def secure_compare(a, b)
      return false if a.bytesize != b.bytesize

      l = a.unpack("C*")
      res = 0
      b.each_byte { |byte| res |= byte ^ l.shift }
      res.zero?
    end
  end
end
