# Task 029: Cloud Storage Configuration

## Objective
Configure Active Storage to use cloud storage (S3/GCS) instead of local disk.

## Prerequisites
- None

## Current State
- `config/environments/production.rb` uses `:local` storage

---

## Steps

### Step 1: Choose Provider & Add Gem

**For AWS S3:**
```ruby
# Gemfile
gem "aws-sdk-s3", require: false
```

**For Google Cloud Storage:**
```ruby
# Gemfile
gem "google-cloud-storage", require: false
```

### Step 2: Configure storage.yml

```yaml
# config/storage.yml
local:
  service: Disk
  root: <%= Rails.root.join("storage") %>

amazon:
  service: S3
  access_key_id: <%= ENV["AWS_ACCESS_KEY_ID"] %>
  secret_access_key: <%= ENV["AWS_SECRET_ACCESS_KEY"] %>
  region: <%= ENV.fetch("AWS_REGION", "us-east-1") %>
  bucket: <%= ENV["AWS_S3_BUCKET"] %>

google:
  service: GCS
  project: <%= ENV["GCS_PROJECT"] %>
  credentials: <%= ENV["GCS_CREDENTIALS"] %>
  bucket: <%= ENV["GCS_BUCKET"] %>
```

### Step 3: Update Production Environment

```ruby
# config/environments/production.rb
config.active_storage.service = :amazon  # or :google
```

### Step 4: Set Environment Variables

```bash
# .env.production (do not commit)
AWS_ACCESS_KEY_ID=your-key
AWS_SECRET_ACCESS_KEY=your-secret
AWS_REGION=us-east-1
AWS_S3_BUCKET=opensass-production
```

### Step 5: Create S3 Bucket with CORS (if using S3)

```json
{
  "CORSRules": [
    {
      "AllowedOrigins": ["https://yourdomain.com"],
      "AllowedMethods": ["GET", "PUT"],
      "AllowedHeaders": ["*"],
      "MaxAgeSeconds": 3600
    }
  ]
}
```

---

## Success Criteria

- [ ] Cloud storage gem added to Gemfile
- [ ] `storage.yml` configured for cloud provider
- [ ] `production.rb` uses cloud storage service
- [ ] Environment variables documented
- [ ] File uploads work in production
