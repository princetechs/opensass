# frozen_string_literal: true

class ServerPlan
  attr_reader :id, :provider, :name, :display_name, :vcpus, :ram_gb, :disk_gb,
              :price_cents, :regions, :featured, :internal

  def initialize(attrs = {})
    attrs.each { |k, v| instance_variable_set(:"@#{k}", v) }
  end

  def price_dollars
    price_cents / 100.0
  end

  def price_label
    price_cents.zero? ? "Free" : "$#{price_dollars.to_i}/mo"
  end

  def specs_label
    parts = ["#{vcpus} vCPU", "#{ram_gb} GB RAM"]
    parts << "#{disk_gb} GB SSD" if disk_gb
    parts.join(" · ")
  end

  # Default regions (handled internally, not shown to user)
  DEFAULT_AWS_REGION = "ap-south-1"
  DEFAULT_HETZNER_REGION = "fsn1"

  PLANS = [
    new(
      id: "standard", provider: "aws", name: "t3.small",
      display_name: "Standard", vcpus: 2, ram_gb: 2, disk_gb: 20,
      price_cents: 800, featured: false, internal: false,
      regions: [{ id: DEFAULT_AWS_REGION, name: "Mumbai, IN" }]
    ),
    new(
      id: "pro", provider: "aws", name: "c7i-flex.large",
      display_name: "Pro", vcpus: 2, ram_gb: 4, disk_gb: 40,
      price_cents: 1500, featured: true, internal: false,
      regions: [{ id: DEFAULT_AWS_REGION, name: "Mumbai, IN" }]
    )
  ].freeze

  def self.all
    PLANS
  end

  def self.find(id)
    PLANS.find { |p| p.id == id }
  end

  def self.for_subscribers
    PLANS.reject(&:internal)
  end

  def default_region
    regions&.first&.dig(:id) || DEFAULT_AWS_REGION
  end
end
