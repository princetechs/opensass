# frozen_string_literal: true

class CreateContainers < ActiveRecord::Migration[8.0]
  def change
    create_table :containers do |t|
      t.references :project, null: false, foreign_key: true
      t.string :docker_id
      t.string :status, default: "created"
      t.integer :host_port
      t.string :health_status, default: "unknown"
      t.datetime :started_at
      t.datetime :stopped_at
      t.datetime :last_health_check

      t.timestamps
    end

    add_index :containers, :docker_id, unique: true
    add_index :containers, :status
    add_index :containers, :host_port, unique: true
  end
end
