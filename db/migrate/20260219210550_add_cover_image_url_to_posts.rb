class AddCoverImageUrlToPosts < ActiveRecord::Migration[8.0]
  def change
    add_column :posts, :cover_image_url, :string
  end
end
