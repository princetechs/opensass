# frozen_string_literal: true

class CreateWorkerNodes < ActiveRecord::Migration[8.0]
  def change
    create_table :worker_nodes do |t|
      t.references :cloud_provider, null: true, foreign_key: true
      t.string :instance_id
      t.string :public_ip
      t.string :private_ip
      t.string :status, default: "provisioning", null: false
      t.string :instance_type
      t.string :region
      t.integer :total_memory_mb
      t.integer :allocated_memory_mb, default: 0, null: false
      t.float :total_cpus
      t.float :allocated_cpus, default: 0.0, null: false
      t.integer :max_containers
      t.integer :container_count, default: 0, null: false
      t.text :ssh_private_key
      t.string :ssh_user, default: "ec2-user"
      t.datetime :last_health_check
      t.text :error_message
      t.datetime :launched_at

      t.timestamps
    end

    add_index :worker_nodes, :status
    add_index :worker_nodes, :instance_id, unique: true
  end
end
