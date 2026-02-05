# frozen_string_literal: true

class CreateProjects < ActiveRecord::Migration[8.0]
  def change
    create_table :projects do |t|
      t.references :tenant, null: false, foreign_key: true
      t.references :created_by, null: false, foreign_key: { to_table: :users }
      t.string :name, null: false
      t.text :description
      t.string :status, default: "pending"
      t.string :gateway_token

      t.timestamps
    end

    add_index :projects, [:tenant_id, :name], unique: true
    add_index :projects, :status
  end
end
