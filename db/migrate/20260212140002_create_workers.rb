# frozen_string_literal: true

class CreateWorkers < ActiveRecord::Migration[8.0]
  def change
    create_table :workers do |t|
      t.references :project, null: false, foreign_key: true
      t.references :cloud_provider, null: false, foreign_key: true
      t.string :instance_id # provider's server ID
      t.string :public_ip
      t.string :status, default: "provisioning", null: false
      t.string :size
      t.string :region
      t.text :ssh_key # encrypted at model level
      t.text :error_message
      t.datetime :started_at
      t.datetime :stopped_at

      t.timestamps

      t.index [:instance_id], unique: true
      t.index [:status]
      t.index [:public_ip]
    end
  end
end
