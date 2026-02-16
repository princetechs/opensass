# Task 040: Competitive Response — Pricing, Free AI, Free Trial

## Objective
Respond to competitive pressure from ClawHosters (€19/mo, free AI, 3-day trial) and Agent37 ($3.99/mo). Make 1mins the best value in managed OpenClaw hosting.

## Competitive Intel
- **ClawHosters.com**: €19/35/59, free Gemini Flash/DeepSeek included, 3-day trial, German servers, SSH access
- **Agent37.com**: $3.99/mo shared containers on OVH, race-to-bottom pricing
- **openclaw-host-kit**: Free open-source self-hosting toolkit

## Steps

### Phase 1: Pricing Restructure (Priority: HIGH)
1. **New 3-tier pricing model:**
   - Lite: $9/mo (NanoBot engine, shared 256MB, free Gemini Flash)
   - Standard: $24/mo (OpenClaw, shared 2GB, free Gemini Flash)  
   - Pro: $49/mo (OpenClaw, dedicated 4GB, free Gemini Flash + priority)
2. Update `ServerPlan` records in database
3. Update landing page pricing section
4. Update Creem.io products (when payment is ready)
5. Update JSON-LD pricing schema
6. Update all blog posts referencing pricing

### Phase 2: Free AI (Gemini Flash) — No API Key Needed (Priority: HIGH)
1. Get a Gemini API key (free tier: 15 RPM, 1M tokens/day)
2. Add platform default LLM config to `ConfigBuilder`
3. If user has no API key → inject platform Gemini Flash key
4. If user has BYOK → use their key (overrides platform default)
5. Add usage tracking per user (to enforce free tier limits)
6. Update landing page: "Free AI included — start chatting immediately"

### Phase 3: 3-Day Free Trial (Priority: HIGH)
1. Add `trial_ends_at` logic to project creation (already have field on Tenant)
2. Allow project creation without payment for 3 days
3. After 3 days: pause container, prompt to subscribe
4. Add trial banner in dashboard: "X days left in your free trial"
5. Add trial CTA on landing page

### Phase 4: NanoBot Lite Engine (Priority: MEDIUM)
1. Test NanoBot Docker image — measure RAM, disk, boot time
2. Add `engine` field to Project model (openclaw/nanobot)
3. Update `ConfigBuilder` to generate NanoBot configs
4. Update `SafeDeployer` to handle NanoBot containers
5. Update `PlacementScheduler` — NanoBot containers use less RAM (fit 20+ per server)
6. Create Lite plan UI — simplified project creation for NanoBot
7. Test Telegram/WhatsApp integration with NanoBot

### Phase 5: SSH Access (Priority: LOW)
1. Add optional SSH key field to project settings
2. Inject SSH key into container on deploy
3. Expose container SSH port (2222) through Nginx
4. Document SSH access for users

### Phase 6: Auto-Updates (Priority: LOW)
1. Cron job to check for new OpenClaw/NanoBot Docker image versions
2. Rolling container updates with zero downtime
3. Notify users when update is applied

## Test Cases
- [ ] Landing page shows new pricing (3 tiers)
- [ ] Project creation works without API key (uses platform Gemini Flash)
- [ ] Free trial creates project with 3-day expiry
- [ ] Trial container pauses after 3 days
- [ ] NanoBot container deploys and runs on Telegram
- [ ] NanoBot container uses <200MB RAM
- [ ] Pricing schema/JSON-LD matches new plans
- [ ] BYOK overrides platform default LLM

## Success Criteria
- Entry price undercuts ClawHosters (€19 → our $9)
- Zero-friction signup: Google OAuth → free trial → chatting in 60 seconds
- NanoBot Lite tier achieves 96%+ margin
- All 3 tiers functional end-to-end

## Dependencies
- Creem.io payment integration (Task 035)
- Gemini API key (free, Sandip to generate at ai.google.dev)

## Competitors to Monitor
- clawhosters.com (main threat — similar model, better UX currently)
- agent37.com (price leader — likely unsustainable)
- clawsai.io (parked domain, watch for launch)
- openclaw-host-kit on GitHub (open source alternative)
