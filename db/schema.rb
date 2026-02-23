# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.0].define(version: 2026_02_21_180705) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "active_admin_comments", force: :cascade do |t|
    t.string "namespace"
    t.text "body"
    t.string "resource_type"
    t.bigint "resource_id"
    t.string "author_type"
    t.bigint "author_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["author_type", "author_id"], name: "index_active_admin_comments_on_author"
    t.index ["namespace"], name: "index_active_admin_comments_on_namespace"
    t.index ["resource_type", "resource_id"], name: "index_active_admin_comments_on_resource"
  end

  create_table "admin_users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_admin_users_on_email", unique: true
    t.index ["reset_password_token"], name: "index_admin_users_on_reset_password_token", unique: true
  end

  create_table "api_tokens", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "tenant_id", null: false
    t.string "name", null: false
    t.string "token_digest", null: false
    t.datetime "last_used_at"
    t.datetime "expires_at"
    t.datetime "revoked_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["tenant_id"], name: "index_api_tokens_on_tenant_id"
    t.index ["token_digest", "revoked_at", "expires_at"], name: "index_api_tokens_on_token_digest_and_revoked_at_and_expires_at"
    t.index ["token_digest"], name: "index_api_tokens_on_token_digest", unique: true
    t.index ["user_id", "tenant_id"], name: "index_api_tokens_on_user_id_and_tenant_id"
    t.index ["user_id"], name: "index_api_tokens_on_user_id"
  end

  create_table "cloud_providers", force: :cascade do |t|
    t.bigint "tenant_id"
    t.string "name", null: false
    t.string "provider_type", null: false
    t.string "api_credentials"
    t.string "region"
    t.string "default_size"
    t.jsonb "config", default: {}
    t.boolean "active", default: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_cloud_providers_on_active"
    t.index ["name"], name: "idx_cloud_providers_platform_name", unique: true, where: "(tenant_id IS NULL)"
    t.index ["provider_type"], name: "index_cloud_providers_on_provider_type"
    t.index ["tenant_id", "name"], name: "idx_cloud_providers_tenant_name", unique: true, where: "(tenant_id IS NOT NULL)"
    t.index ["tenant_id"], name: "index_cloud_providers_on_tenant_id"
  end

  create_table "containers", force: :cascade do |t|
    t.integer "project_id", null: false
    t.string "docker_id"
    t.string "status", default: "created"
    t.integer "host_port"
    t.string "health_status", default: "unknown"
    t.datetime "started_at"
    t.datetime "stopped_at"
    t.datetime "last_health_check"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "worker_node_id"
    t.integer "memory_mb"
    t.float "cpus"
    t.integer "port"
    t.index ["docker_id"], name: "index_containers_on_docker_id", unique: true
    t.index ["project_id"], name: "index_containers_on_project_id"
    t.index ["status", "stopped_at"], name: "index_containers_on_status_and_stopped_at"
    t.index ["status"], name: "index_containers_on_status"
    t.index ["stopped_at"], name: "index_containers_on_stopped_at"
    t.index ["worker_node_id", "host_port"], name: "index_containers_on_worker_and_port", unique: true
    t.index ["worker_node_id"], name: "index_containers_on_worker_node_id"
  end

  create_table "llm_configs", force: :cascade do |t|
    t.integer "project_id", null: false
    t.string "provider", null: false
    t.string "api_key"
    t.string "llm_model"
    t.boolean "is_primary", default: false
    t.boolean "enabled", default: true
    t.json "settings", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["project_id", "is_primary"], name: "index_llm_configs_on_project_id_and_is_primary"
    t.index ["project_id"], name: "index_llm_configs_on_project_id"
    t.index ["provider"], name: "index_llm_configs_on_provider"
  end

  create_table "memberships", force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "tenant_id", null: false
    t.string "role", default: "member"
    t.datetime "accepted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["role"], name: "index_memberships_on_role"
    t.index ["tenant_id", "role", "accepted_at"], name: "index_memberships_on_tenant_id_and_role_and_accepted_at"
    t.index ["tenant_id"], name: "index_memberships_on_tenant_id"
    t.index ["user_id", "tenant_id"], name: "index_memberships_on_user_id_and_tenant_id", unique: true
    t.index ["user_id"], name: "index_memberships_on_user_id"
  end

  create_table "posts", force: :cascade do |t|
    t.string "title", null: false
    t.string "slug", null: false
    t.text "body", null: false
    t.string "meta_description"
    t.string "meta_keywords"
    t.datetime "published_at"
    t.string "author_name"
    t.integer "reading_time_minutes"
    t.boolean "featured", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "cover_image_url"
    t.index ["slug"], name: "index_posts_on_slug", unique: true
  end

  create_table "projects", force: :cascade do |t|
    t.integer "tenant_id", null: false
    t.integer "created_by_id", null: false
    t.string "name", null: false
    t.text "description"
    t.string "status", default: "pending"
    t.string "gateway_token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "server_plan"
    t.string "server_region"
    t.jsonb "settings", default: {}
    t.string "subscription_id"
    t.string "subscription_status"
    t.string "checkout_session_id"
    t.string "payment_status", default: "pending"
    t.datetime "pass_expires_at"
    t.string "provision_step"
    t.text "provision_log"
    t.text "warnings"
    t.index ["created_by_id"], name: "index_projects_on_created_by_id"
    t.index ["payment_status"], name: "index_projects_on_payment_status"
    t.index ["status", "payment_status"], name: "index_projects_on_status_and_payment_status"
    t.index ["status"], name: "index_projects_on_status"
    t.index ["tenant_id", "name"], name: "index_projects_on_tenant_id_and_name", unique: true
    t.index ["tenant_id"], name: "index_projects_on_tenant_id"
  end

  create_table "tenants", force: :cascade do |t|
    t.string "name", null: false
    t.string "subdomain", null: false
    t.string "plan", default: "free"
    t.json "settings", default: {}
    t.boolean "active", default: true
    t.datetime "trial_ends_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["active"], name: "index_tenants_on_active"
    t.index ["subdomain"], name: "index_tenants_on_subdomain", unique: true
  end

  create_table "user_api_keys", force: :cascade do |t|
    t.integer "user_id", null: false
    t.string "provider", null: false
    t.string "api_key", null: false
    t.string "name"
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "provider"], name: "index_user_api_keys_on_user_id_and_provider", unique: true
    t.index ["user_id"], name: "index_user_api_keys_on_user_id"
  end

  create_table "users", force: :cascade do |t|
    t.string "email", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at"
    t.datetime "remember_created_at"
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at"
    t.datetime "last_sign_in_at"
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at"
    t.datetime "confirmation_sent_at"
    t.string "unconfirmed_email"
    t.string "first_name"
    t.string "last_name"
    t.boolean "admin", default: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "failed_attempts", default: 0, null: false
    t.string "unlock_token"
    t.datetime "locked_at"
    t.string "subscription_status", default: "unverified"
    t.datetime "trial_started_at"
    t.datetime "trial_ends_at"
    t.datetime "subscription_started_at"
    t.datetime "subscription_ends_at"
    t.string "payment_provider"
    t.string "payment_customer_id"
    t.datetime "last_payment_at"
    t.string "subscription_plan_name"
    t.decimal "subscription_amount", precision: 10, scale: 2
    t.string "provider"
    t.string "uid"
    t.index ["confirmation_token"], name: "index_users_on_confirmation_token", unique: true
    t.index ["email"], name: "index_users_on_email", unique: true
    t.index ["payment_customer_id"], name: "index_users_on_payment_customer_id"
    t.index ["provider", "uid"], name: "index_users_on_provider_and_uid", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["subscription_status", "subscription_ends_at"], name: "index_users_on_subscription_status_and_subscription_ends_at"
    t.index ["subscription_status", "trial_ends_at"], name: "index_users_on_subscription_status_and_trial_ends_at"
    t.index ["subscription_status"], name: "index_users_on_subscription_status"
    t.index ["unlock_token"], name: "index_users_on_unlock_token", unique: true
  end

  create_table "worker_nodes", force: :cascade do |t|
    t.bigint "cloud_provider_id"
    t.string "instance_id"
    t.string "public_ip"
    t.string "private_ip"
    t.string "status", default: "provisioning", null: false
    t.string "instance_type"
    t.string "region"
    t.integer "total_memory_mb"
    t.integer "allocated_memory_mb", default: 0, null: false
    t.float "total_cpus"
    t.float "allocated_cpus", default: 0.0, null: false
    t.integer "max_containers"
    t.integer "container_count", default: 0, null: false
    t.text "ssh_private_key"
    t.string "ssh_user", default: "ec2-user"
    t.datetime "last_health_check"
    t.text "error_message"
    t.datetime "launched_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cloud_provider_id"], name: "index_worker_nodes_on_cloud_provider_id"
    t.index ["instance_id"], name: "index_worker_nodes_on_instance_id", unique: true
    t.index ["status", "container_count", "max_containers"], name: "index_worker_nodes_containers"
    t.index ["status", "total_memory_mb", "allocated_memory_mb"], name: "index_worker_nodes_capacity"
    t.index ["status"], name: "index_worker_nodes_on_status"
  end

  create_table "workers", force: :cascade do |t|
    t.bigint "project_id", null: false
    t.bigint "cloud_provider_id", null: false
    t.string "instance_id"
    t.string "public_ip"
    t.string "status", default: "provisioning", null: false
    t.string "size"
    t.string "region"
    t.text "ssh_key"
    t.text "error_message"
    t.datetime "started_at"
    t.datetime "stopped_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["cloud_provider_id"], name: "index_workers_on_cloud_provider_id"
    t.index ["instance_id"], name: "index_workers_on_instance_id", unique: true
    t.index ["project_id"], name: "index_workers_on_project_id"
    t.index ["public_ip"], name: "index_workers_on_public_ip"
    t.index ["status"], name: "index_workers_on_status"
  end

  add_foreign_key "api_tokens", "tenants"
  add_foreign_key "api_tokens", "users"
  add_foreign_key "cloud_providers", "tenants"
  add_foreign_key "containers", "projects"
  add_foreign_key "containers", "worker_nodes"
  add_foreign_key "llm_configs", "projects"
  add_foreign_key "memberships", "tenants"
  add_foreign_key "memberships", "users"
  add_foreign_key "projects", "tenants"
  add_foreign_key "projects", "users", column: "created_by_id"
  add_foreign_key "user_api_keys", "users"
  add_foreign_key "worker_nodes", "cloud_providers"
  add_foreign_key "workers", "cloud_providers"
  add_foreign_key "workers", "projects"
end
