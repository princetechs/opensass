class AddLastPaymentAtToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :last_payment_at, :datetime
    add_column :users, :subscription_plan_name, :string
    add_column :users, :subscription_amount, :decimal, precision: 10, scale: 2
  end
end
