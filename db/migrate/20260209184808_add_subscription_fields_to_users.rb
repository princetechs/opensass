class AddSubscriptionFieldsToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :subscription_status, :string, default: 'unverified'
    add_column :users, :trial_started_at, :datetime
    add_column :users, :trial_ends_at, :datetime
    add_column :users, :subscription_started_at, :datetime
    add_column :users, :subscription_ends_at, :datetime
    add_column :users, :payment_provider, :string
    add_column :users, :payment_customer_id, :string

    add_index :users, :subscription_status
    add_index :users, :payment_customer_id
  end
end

