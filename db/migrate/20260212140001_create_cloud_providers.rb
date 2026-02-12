# frozen_string_literal: true

class CreateCloudProviders < ActiveRecord::Migration[8.0]
  def change
    create_table :cloud_providers do |t|
      t.references :tenant, null: false, foreign_key: true
      t.string :name, null: false
      t.string :provider_type, null: false # aws, hetzner
      t.string :api_credentials # encrypted at model level
      t.string :region
      t.string :default_size
      t.jsonb :config, default: {}
      t.boolean :active, default: true

      t.timestamps

      t.index [:tenant_id, :name], unique: true
      t.index [:provider_type]
      t.index [:active]
    end
  end
end
