# frozen_string_literal: true

class CreateTenants < ActiveRecord::Migration[8.0]
  def change
    create_table :tenants do |t|
      t.string :name, null: false
      t.string :subdomain, null: false
      t.string :plan, default: "free"
      t.json :settings, default: {}
      t.boolean :active, default: true
      t.datetime :trial_ends_at

      t.timestamps
    end

    add_index :tenants, :subdomain, unique: true
    add_index :tenants, :active
  end
end
