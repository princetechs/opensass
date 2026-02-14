# frozen_string_literal: true

class AddSubscriptionFieldsToProjects < ActiveRecord::Migration[8.0]
  def change
    add_column :projects, :subscription_id, :string
    add_column :projects, :subscription_status, :string
    add_column :projects, :checkout_session_id, :string
    add_column :projects, :payment_status, :string, default: "pending"
  end
end
