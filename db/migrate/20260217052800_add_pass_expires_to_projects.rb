class AddPassExpiresToProjects < ActiveRecord::Migration[8.0]
  def change
    add_column :projects, :pass_expires_at, :datetime
  end
end
