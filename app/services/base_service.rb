# frozen_string_literal: true

class BaseService
  attr_reader :result, :errors

  def self.call(...)
    new(...).call
  end

  def initialize(params = {})
    @params = params
    @result = nil
    @errors = []
  end

  def call
    ActiveRecord::Base.transaction do
      perform
    end

    success? ? success_response : failure_response
  rescue StandardError => e
    handle_error(e)
    failure_response
  end

  def success?
    @errors.empty?
  end

  private

  def perform
    raise NotImplementedError, "#{self.class} must implement #perform"
  end

  def add_error(message)
    @errors << message
  end

  def success_response
    ServiceResult.new(success: true, data: @result, errors: [])
  end

  def failure_response
    ServiceResult.new(success: false, data: nil, errors: @errors)
  end

  def handle_error(error)
    @errors << error.message
    Rails.logger.error("#{self.class.name}: #{error.message}\n#{error.backtrace.first(5).join("\n")}")
  end
end

class ServiceResult
  attr_reader :data, :errors

  def initialize(success:, data:, errors:)
    @success = success
    @data = data
    @errors = errors
  end

  def success?
    @success
  end

  def failure?
    !success?
  end

  def on_success
    yield(data) if success? && block_given?
    self
  end

  def on_failure
    yield(errors) if failure? && block_given?
    self
  end
end
