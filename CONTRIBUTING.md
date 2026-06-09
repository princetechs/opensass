# Contributing to opensass

First off — thank you. Open source only works because people show up. This document explains how to do that effectively for opensass.

If you're stuck at any step, open a [discussion](https://github.com/princetechs/opensass/discussions) and someone will help. Don't suffer in silence.

---

## Ways to contribute

You don't need to write code to help:

- **Use it and report bugs** — file an [issue](https://github.com/princetechs/opensass/issues/new/choose) with reproduction steps. This is enormously valuable.
- **Improve the docs** — typos, clarifications, "this paragraph confused me" — all welcome.
- **Answer questions** in [Discussions](https://github.com/princetechs/opensass/discussions).
- **Share what you built** — blog post, tweet, video. Tag [@princetechs](https://github.com/princetechs) and we'll boost it.
- **Triage issues** — reproduce open bugs, add labels, point to related issues.
- **Write code** — see below.

---

## Dev setup

### Prerequisites

- Ruby 3.3 (use [rbenv](https://github.com/rbenv/rbenv) or [asdf](https://asdf-vm.com/))
- PostgreSQL 16
- Redis 6
- Docker (for spinning up OpenClaw containers locally)
- Node.js 20+ (for Tailwind CSS builds)

### Setup

```bash
git clone https://github.com/princetechs/opensass.git
cd opensass

bundle install
bin/rails db:setup
cp .env.example .env
# Fill in GOOGLE_OAUTH_CLIENT_ID/SECRET and DODO_API_KEY (sandbox keys are fine)

bin/dev
```

Open <http://localhost:3000>. You should see the landing page.

If something doesn't work, that's a bug in our setup story — please open an issue.

---

## Running tests

```bash
# Full suite (this is what CI runs)
bin/rails db:test:prepare test test:system

# Just unit/model specs
bundle exec rspec

# A single spec
bundle exec rspec spec/services/workers/placement_scheduler_spec.rb

# Linting
bin/rubocop -a              # auto-fix what we can
bin/brakeman --no-pager     # security scan
```

All four CI jobs (`scan_ruby`, `scan_js`, `lint`, `test`) must pass before a PR is mergeable.

---

## Picking something to work on

- **First contribution?** Look for [`good first issue`](https://github.com/princetechs/opensass/labels/good%20first%20issue). These are scoped to be doable in a few hours by someone new to the codebase.
- **Want a bigger project?** Look at the [roadmap in the README](./README.md#-roadmap) or [`help wanted`](https://github.com/princetechs/opensass/labels/help%20wanted) issues.
- **Something not listed?** Open an issue describing what you want to do **before** you start coding. We'll help you scope it so you don't end up with a PR we can't merge.

> ⚠️ **Please don't open a 2000-line PR without discussing it first.** It will sit. Talk to us first; we can almost certainly help you split it into something mergeable.

---

## PR checklist

Before opening a PR, make sure:

- [ ] You opened an issue first (or your change is small and obvious — typos, etc.)
- [ ] Branch is up to date with `main`
- [ ] `bundle exec rspec` passes
- [ ] `bin/rubocop` passes (or you've added a justified disable)
- [ ] `bin/brakeman --no-pager` passes
- [ ] You've added tests for new behavior
- [ ] You've updated docs if you changed behavior users will notice
- [ ] PR description explains **why** the change exists, not just **what** it does
- [ ] No drive-by refactors mixed in — keep the PR focused

We use **squash merge**, so your individual commits don't need to be perfect — but please make the PR title and description count, because that becomes the commit message.

---

## Commit messages

Keep them short, present-tense, imperative:

- `Fix: bin-packer skips workers in 'draining' state`
- `Add: Hetzner CX42 instance type to provider config`
- `Refactor: extract config building from ContainerProvisionJob`

Skip ticket numbers in titles (they go in the body).

---

## Code style

- We use [`rubocop-rails-omakase`](https://github.com/rails/rubocop-rails-omakase) — Rails-style defaults. If you disagree with a rule, that's a conversation, not a PR.
- Prefer service objects in `app/services/` over fat models/controllers for non-trivial logic.
- Service objects expose `.call` as the entry point.
- Use [AASM](https://github.com/aasm/aasm) for any model with more than two states.
- Tests use RSpec + FactoryBot. Avoid `let!` and `before { create ... }` — use factories explicitly in the example.
- No mocks for the database. Hit a real test DB. (Past incidents have taught us this lesson.)

---

## Reporting bugs

A great bug report contains:

1. **What you did** — exact steps, including the URL, button clicked, payload.
2. **What you expected.**
3. **What happened** — error message, screenshot, log output.
4. **Environment** — Ruby version, Rails version, OS, whether you're running locally or on a remote worker.

The faster we can reproduce, the faster it gets fixed. Use the [bug report template](https://github.com/princetechs/opensass/issues/new?template=bug_report.yml).

---

## Suggesting features

Use the [feature request template](https://github.com/princetechs/opensass/issues/new?template=feature_request.yml). Tell us:

1. **The problem** — what are you actually trying to do?
2. **What you've tried** so far.
3. **What you'd like opensass to do.**

We sometimes say no — usually because something is out of scope (we want opensass to stay focused on the AI-agent SaaS use case). That's not a judgment of your idea, just a scope call.

---

## Releasing

Maintainers cut releases. If you want a release of a merged fix, open an issue tagged `release-please`.

---

## Code of Conduct

Be kind. Assume good intent. Help newer contributors. Disagree without being a jerk.

Full text: [CODE_OF_CONDUCT.md](./CODE_OF_CONDUCT.md).

---

Thanks for being here. ❤️
