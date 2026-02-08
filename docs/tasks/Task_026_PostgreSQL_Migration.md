# Task 026: PostgreSQL Database Migration

## Objective
Migrate from SQLite to PostgreSQL for production deployment.

## Prerequisites
- None

## Current State
- Development uses SQLite
- `pg` gem is in Gemfile (production group)
- `database.yml` still references SQLite for all environments

---

## Steps

### Step 1: Update database.yml

```yaml
# config/database.yml
default: &default
  adapter: postgresql
  encoding: unicode
  pool: <%= ENV.fetch("RAILS_MAX_THREADS") { 5 } %>
  username: <%= ENV.fetch("DB_USERNAME", "postgres") %>
  password: <%= ENV.fetch("DB_PASSWORD", "") %>
  host: <%= ENV.fetch("DB_HOST", "localhost") %>

development:
  <<: *default
  database: opensass_development

test:
  <<: *default
  database: opensass_test

production:
  primary:
    <<: *default
    database: <%= ENV.fetch("DATABASE_NAME", "opensass_production") %>
    username: <%= ENV["DATABASE_USERNAME"] %>
    password: <%= ENV["DATABASE_PASSWORD"] %>
    host: <%= ENV["DATABASE_HOST"] %>
  cache:
    <<: *default
    database: opensass_production_cache
    migrations_paths: db/cache_migrate
  queue:
    <<: *default
    database: opensass_production_queue
    migrations_paths: db/queue_migrate
  cable:
    <<: *default
    database: opensass_production_cable
    migrations_paths: db/cable_migrate
```

### Step 2: Move pg Gem to Default Group

```ruby
# Gemfile
gem "pg" # Move from production group to default
```

### Step 3: Install PostgreSQL Locally (if needed)

```bash
brew install postgresql@16
brew services start postgresql@16
```

### Step 4: Create Databases

```bash
bin/rails db:create
bin/rails db:migrate
```

### Step 5: Update CI/CD (if applicable)

Add PostgreSQL service to GitHub Actions or other CI:

```yaml
services:
  postgres:
    image: postgres:16
    env:
      POSTGRES_PASSWORD: postgres
    options: --health-cmd pg_isready --health-interval 10s --health-timeout 5s --health-retries 5
```

---

## Migration Strategy (If Data Exists)

### Option A: Fresh Start
1. Deploy new PostgreSQL instance
2. Run migrations
3. Manual data re-entry (suitable for early stage)

### Option B: Data Migration
1. Use `sequel` or `pgloader` to migrate data
2. Verify data integrity
3. Switch connection

---

## Success Criteria

- [ ] `database.yml` configured for PostgreSQL
- [ ] `pg` gem in default group
- [ ] Databases created and migrations run
- [ ] All tests pass with PostgreSQL
- [ ] Production environment uses PostgreSQL
