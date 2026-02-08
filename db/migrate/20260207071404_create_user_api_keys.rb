class CreateUserApiKeys < ActiveRecord::Migration[8.0]
  def change
    create_table :user_api_keys do |t|
      t.references :user, null: false, foreign_key: true
      t.string :provider, null: false
      t.string :api_key, null: false
      t.string :name
      t.boolean :enabled, null: false, default: true

      t.timestamps
    end

    # Ensure one key per provider per user
    add_index :user_api_keys, [ :user_id, :provider ], unique: true
  end
end
