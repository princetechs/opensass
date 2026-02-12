class AddServerPlanToProjects < ActiveRecord::Migration[8.0]
  def change
    add_column :projects, :server_plan, :string
    add_column :projects, :server_region, :string
    add_column :projects, :settings, :jsonb, default: {}
  end
end
