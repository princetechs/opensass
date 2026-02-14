class FixContainerHostPortUniqueness < ActiveRecord::Migration[8.0]
  def change
    remove_index :containers, :host_port, unique: true
    add_index :containers, [:worker_node_id, :host_port], unique: true, name: "index_containers_on_worker_and_port"
  end
end
