# frozen_string_literal: true

class CreateMemberships < ActiveRecord::Migration[8.0]
  def change
    create_table :memberships do |t|
      t.references :user, null: false, foreign_key: true
      t.references :tenant, null: false, foreign_key: true
      t.string :role, default: "member"
      t.datetime :accepted_at

      t.timestamps
    end

    add_index :memberships, [:user_id, :tenant_id], unique: true
    add_index :memberships, :role
  end
end
