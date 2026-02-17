# frozen_string_literal: true

class ServerPlan
  attr_reader :id, :provider, :name, :display_name, :vcpus, :ram_gb, :disk_gb,
              :price_cents, :regions, :featured, :internal, :creem_product_id,
              :memory_limit_mb, :is_pass, :upgrades_to, :pass_days, :description

  def initialize(attrs = {})
    attrs.each { |k, v| instance_variable_set(:"@#{k}", v) }
  end

  def price_dollars
    price_cents / 100.0
  end

  def price_label
    return "$#{'%.2f' % price_dollars}/7 days" if is_pass
    price_cents.zero? ? "Free" : "$#{'%.2f' % price_dollars}/mo"
  end

  def specs_label
    parts = ["#{vcpus} vCPU", "#{ram_gb} GB RAM"]
    parts << "#{disk_gb} GB SSD" if disk_gb
    parts.join(" · ")
  end

  def pass?
    is_pass == true
  end

  # Default regions (handled internally, not shown to user)
  DEFAULT_AWS_REGION = "ap-south-1"
  DEFAULT_HETZNER_REGION = "ash"

  PLAN_DEFINITIONS = [
    {
      id: "pass", provider: "hetzner", name: "cpx21",
      display_name: "7-Day Pass", vcpus: 3, ram_gb: 1, disk_gb: 40,
      price_cents: 200, featured: false, internal: false,
      is_pass: true, pass_days: 7, upgrades_to: "starter",
      memory_limit_mb: 1024,
      description: "Try for 7 days. Auto-upgrades to Starter.",
      creem_product_id: ENV.fetch("CREEM_PRODUCT_PASS", "prod_77SBrRLsqYSJxeipsV3nVk"),
      regions: [{ id: DEFAULT_HETZNER_REGION, name: "Ashburn, US" }]
    },
    {
      id: "starter", provider: "hetzner", name: "cpx21",
      display_name: "Starter", vcpus: 3, ram_gb: 1, disk_gb: 40,
      price_cents: 699, featured: false, internal: false,
      memory_limit_mb: 1024,
      description: "Perfect for personal AI assistants.",
      creem_product_id: ENV.fetch("CREEM_PRODUCT_STARTER", "prod_6KyFjvfWCtioqiDZvKz7yr"),
      regions: [{ id: DEFAULT_HETZNER_REGION, name: "Ashburn, US" }]
    },
    {
      id: "standard", provider: "hetzner", name: "cpx21",
      display_name: "Standard", vcpus: 3, ram_gb: 2, disk_gb: 40,
      price_cents: 999, featured: true, internal: false,
      memory_limit_mb: 1536,
      description: "For power users. More memory, more channels.",
      creem_product_id: ENV.fetch("CREEM_PRODUCT_STANDARD", "prod_77hXlpuuhaEhE9pxQXKzo3"),
      regions: [{ id: DEFAULT_HETZNER_REGION, name: "Ashburn, US" }]
    },
    {
      id: "pro", provider: "hetzner", name: "cpx21",
      display_name: "Pro", vcpus: 3, ram_gb: 4, disk_gb: 40,
      price_cents: 1999, featured: false, internal: false,
      memory_limit_mb: 3584,
      description: "Dedicated resources. All channels. Priority support.",
      creem_product_id: ENV.fetch("CREEM_PRODUCT_PRO", "prod_5c2diS2LTAYd1jFwNtTzxK"),
      regions: [{ id: DEFAULT_HETZNER_REGION, name: "Ashburn, US" }]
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

    def monthly_plans
      plans.reject { |p| p.pass? || p.internal }
    end

    def pass_plan
      plans.find(&:pass?)
    end

    def find_by_creem_product(product_id)
      plans.find { |p| p.creem_product_id == product_id }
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
    regions&.first&.dig(:id) || DEFAULT_HETZNER_REGION
  end
end
