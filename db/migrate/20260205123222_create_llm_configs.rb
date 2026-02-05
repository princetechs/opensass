# frozen_string_literal: true

class CreateLlmConfigs < ActiveRecord::Migration[8.0]
  def change
    create_table :llm_configs do |t|
      t.references :project, null: false, foreign_key: true
      t.string :provider, null: false
      t.string :api_key
      t.string :llm_model
      t.boolean :is_primary, default: false
      t.boolean :enabled, default: true
      t.json :settings, default: {}

      t.timestamps
    end

    add_index :llm_configs, [:project_id, :is_primary]
    add_index :llm_configs, :provider
  end
end
