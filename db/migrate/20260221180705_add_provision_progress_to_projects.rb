class AddProvisionProgressToProjects < ActiveRecord::Migration[8.0]
  def change
    add_column :projects, :provision_step, :string
    add_column :projects, :provision_log, :text
    add_column :projects, :warnings, :text
  end
end
