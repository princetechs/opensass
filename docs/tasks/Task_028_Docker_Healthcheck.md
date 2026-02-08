# Task 028: Docker Healthcheck Configuration

## Objective
Add healthcheck to Dockerfile and configure container orchestration for production.

## Prerequisites
- Dockerfile exists

## Current State
- No `HEALTHCHECK` instruction in Dockerfile
- No production Docker Compose or orchestration manifests

---

## Steps

### Step 1: Add HEALTHCHECK to Dockerfile

```dockerfile
# Dockerfile (add before CMD)
HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
  CMD curl -f http://localhost:3000/up || exit 1
```

### Step 2: Add curl to Runtime Packages

```dockerfile
# Update apt-get install line
RUN apt-get update -qq && \
    apt-get install --no-install-recommends -y curl libvips postgresql-client && \
    rm -rf /var/lib/apt/lists /var/cache/apt/archives
```

### Step 3: Create Production Docker Compose

```yaml
# docker-compose.production.yml
services:
  app:
    build: .
    ports:
      - "3000:3000"
    environment:
      RAILS_ENV: production
      DATABASE_URL: postgres://postgres:password@db:5432/opensass_production
      SECRET_KEY_BASE: ${SECRET_KEY_BASE}
      RAILS_MASTER_KEY: ${RAILS_MASTER_KEY}
    depends_on:
      db:
        condition: service_healthy
    healthcheck:
      test: ["CMD", "curl", "-f", "http://localhost:3000/up"]
      interval: 30s
      timeout: 10s
      retries: 3
      start_period: 10s
    restart: unless-stopped

  db:
    image: postgres:16
    volumes:
      - postgres_data:/var/lib/postgresql/data
    environment:
      POSTGRES_PASSWORD: password
      POSTGRES_DB: opensass_production
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U postgres"]
      interval: 10s
      timeout: 5s
      retries: 5

volumes:
  postgres_data:
```

### Step 4: Add Reverse Proxy (Nginx/Traefik)

```yaml
# Add to docker-compose.production.yml
  nginx:
    image: nginx:alpine
    ports:
      - "80:80"
      - "443:443"
    volumes:
      - ./nginx.conf:/etc/nginx/nginx.conf:ro
      - ./certs:/etc/nginx/certs:ro
    depends_on:
      - app
    restart: unless-stopped
```

---

## Success Criteria

- [ ] Dockerfile includes `HEALTHCHECK` instruction
- [ ] `curl` is installed in the runtime image
- [ ] `docker-compose.production.yml` exists
- [ ] All services have healthchecks configured
- [ ] Containers restart automatically on failure
