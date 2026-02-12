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

  PLANS = [
    new(
      id: "hetzner-cx22", provider: "hetzner", name: "CX22",
      display_name: "Starter", vcpus: 2, ram_gb: 4, disk_gb: 40,
      price_cents: 1200, featured: false, internal: false,
      regions: [
        { id: "fsn1", name: "Falkenstein, DE" },
        { id: "nbg1", name: "Nuremberg, DE" },
        { id: "hel1", name: "Helsinki, FI" },
        { id: "ash",  name: "Ashburn, US" },
        { id: "hil",  name: "Hillsboro, US" },
        { id: "sin",  name: "Singapore" }
      ]
    ),
    new(
      id: "hetzner-cx32", provider: "hetzner", name: "CX32",
      display_name: "Growth", vcpus: 3, ram_gb: 8, disk_gb: 80,
      price_cents: 1800, featured: true, internal: false,
      regions: [
        { id: "fsn1", name: "Falkenstein, DE" },
        { id: "nbg1", name: "Nuremberg, DE" },
        { id: "hel1", name: "Helsinki, FI" },
        { id: "ash",  name: "Ashburn, US" },
        { id: "hil",  name: "Hillsboro, US" },
        { id: "sin",  name: "Singapore" }
      ]
    ),
    new(
      id: "hetzner-cx42", provider: "hetzner", name: "CX42",
      display_name: "Pro", vcpus: 4, ram_gb: 16, disk_gb: 160,
      price_cents: 3000, featured: false, internal: false,
      regions: [
        { id: "fsn1", name: "Falkenstein, DE" },
        { id: "nbg1", name: "Nuremberg, DE" },
        { id: "hel1", name: "Helsinki, FI" },
        { id: "ash",  name: "Ashburn, US" },
        { id: "hil",  name: "Hillsboro, US" },
        { id: "sin",  name: "Singapore" }
      ]
    ),
    new(
      id: "hetzner-cx52", provider: "hetzner", name: "CX52",
      display_name: "Business", vcpus: 8, ram_gb: 32, disk_gb: 240,
      price_cents: 5500, featured: false, internal: false,
      regions: [
        { id: "fsn1", name: "Falkenstein, DE" },
        { id: "nbg1", name: "Nuremberg, DE" },
        { id: "hel1", name: "Helsinki, FI" },
        { id: "ash",  name: "Ashburn, US" },
        { id: "hil",  name: "Hillsboro, US" },
        { id: "sin",  name: "Singapore" }
      ]
    ),
    new(
      id: "aws-free", provider: "aws", name: "c7i-flex.large",
      display_name: "Dev (Internal)", vcpus: 2, ram_gb: 4, disk_gb: nil,
      price_cents: 0, featured: false, internal: true,
      regions: [
        { id: "ap-south-1", name: "Mumbai, IN" },
        { id: "us-east-1", name: "N. Virginia, US" }
      ]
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
end
