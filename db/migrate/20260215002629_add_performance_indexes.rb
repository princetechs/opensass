class AddPerformanceIndexes < ActiveRecord::Migration[8.0]
  disable_ddl_transaction!
  
  def change
    # Container cleanup queries performance
    add_index :containers, :stopped_at, algorithm: :concurrently
    add_index :containers, [:status, :stopped_at], algorithm: :concurrently

    # User subscription queries performance  
    add_index :users, [:subscription_status, :trial_ends_at], algorithm: :concurrently
    add_index :users, [:subscription_status, :subscription_ends_at], algorithm: :concurrently

    # Project payment filtering
    add_index :projects, :payment_status, algorithm: :concurrently
    add_index :projects, [:status, :payment_status], algorithm: :concurrently

    # Worker node capacity queries (most critical for performance)
    add_index :worker_nodes, [:status, :total_memory_mb, :allocated_memory_mb], 
              algorithm: :concurrently, 
              name: 'index_worker_nodes_capacity'
    add_index :worker_nodes, [:status, :container_count, :max_containers], 
              algorithm: :concurrently,
              name: 'index_worker_nodes_containers'

    # API token lookups
    add_index :api_tokens, [:token_digest, :revoked_at, :expires_at], algorithm: :concurrently
    
    # Membership queries for tenant access
    add_index :memberships, [:tenant_id, :role, :accepted_at], algorithm: :concurrently
  end
end
