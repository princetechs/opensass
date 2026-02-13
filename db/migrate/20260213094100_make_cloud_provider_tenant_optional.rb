# frozen_string_literal: true

class MakeCloudProviderTenantOptional < ActiveRecord::Migration[7.1]
  def change
    change_column_null :cloud_providers, :tenant_id, true
    # Remove the tenant-scoped unique index and add a new one that handles nulls
    remove_index :cloud_providers, [:tenant_id, :name]
    add_index :cloud_providers, [:tenant_id, :name], unique: true, where: "tenant_id IS NOT NULL", name: "idx_cloud_providers_tenant_name"
    add_index :cloud_providers, :name, unique: true, where: "tenant_id IS NULL", name: "idx_cloud_providers_platform_name"
  end
end
