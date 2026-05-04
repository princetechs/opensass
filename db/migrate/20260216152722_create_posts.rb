class CreatePosts < ActiveRecord::Migration[8.0]
  def change
    create_table :posts do |t|
      t.string :title, null: false
      t.string :slug, null: false
      t.text :body, null: false
      t.string :meta_description
      t.string :meta_keywords
      t.datetime :published_at
      t.string :author_name
      t.integer :reading_time_minutes
      t.boolean :featured, default: false

      t.timestamps
    end
    add_index :posts, :slug, unique: true
  end
end
