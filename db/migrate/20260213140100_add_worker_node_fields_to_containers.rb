# frozen_string_literal: true

class AddWorkerNodeFieldsToContainers < ActiveRecord::Migration[8.0]
  def change
    add_reference :containers, :worker_node, null: true, foreign_key: true
    add_column :containers, :memory_mb, :integer
    add_column :containers, :cpus, :float
    add_column :containers, :port, :integer
  end
end
