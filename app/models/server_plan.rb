# frozen_string_literal: true

class ServerPlan
  attr_reader :id, :provider, :name, :display_name, :vcpus, :ram_gb, :disk_gb,
              :price_cents, :regions, :featured, :internal, :polar_product_id

  def initialize(attrs = {})
    attrs.each { |k, v| instance_variable_set(:"@#{k}", v) }
  end

  def price_dollars
    price_cents / 100.0
  end

  def price_label
    price_cents.zero? ? "Free" : "$#{'%.2f' % price_dollars}/mo"
  end

  def specs_label
    parts = ["#{vcpus} vCPU", "#{ram_gb} GB RAM"]
    parts << "#{disk_gb} GB SSD" if disk_gb
    parts.join(" · ")
  end

  # Default regions (handled internally, not shown to user)
  DEFAULT_AWS_REGION = "ap-south-1"
  DEFAULT_HETZNER_REGION = "fsn1"

  PLAN_DEFINITIONS = [
    {
      id: "standard", provider: "aws", name: "t3.small",
      display_name: "Starter", vcpus: 2, ram_gb: 2, disk_gb: 20,
      price_cents: 4410, featured: false, internal: false,
      polar_product_id: ENV.fetch("POLAR_PRODUCT_STANDARD", "d2325641-57a5-4305-bbec-1d8715e6e26b"),
      regions: [{ id: DEFAULT_AWS_REGION, name: "Mumbai, IN" }]
    },
    {
      id: "pro", provider: "aws", name: "c7i-flex.large",
      display_name: "Pro", vcpus: 2, ram_gb: 4, disk_gb: 40,
      price_cents: 5720, featured: true, internal: false,
      polar_product_id: ENV.fetch("POLAR_PRODUCT_PRO", "0ca6c162-4d46-4bfc-b458-4909e662d3a3"),
      regions: [{ id: DEFAULT_AWS_REGION, name: "Mumbai, IN" }]
    }
  ].freeze

  @cached_plans = nil
  @cache_time = nil
  CACHE_TTL = 1.hour

  class << self
    def all
      plans
    end

    def find(id)
      plans.find { |p| p.id == id }
    end

    def for_subscribers
      plans.reject(&:internal)
    end

    def reset_cache!
      @cached_plans = nil
      @cache_time = nil
    end

    private

    def plans
      if @cached_plans && @cache_time && (Time.current - @cache_time) < CACHE_TTL
        return @cached_plans
      end

      @cached_plans = PLAN_DEFINITIONS.map { |d| new(d) }
      @cache_time = Time.current
      @cached_plans
    end
  end

  def default_region
    regions&.first&.dig(:id) || DEFAULT_AWS_REGION
  end
end
