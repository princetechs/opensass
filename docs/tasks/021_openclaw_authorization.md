# Task 021: OpenClaw Gateway Authorization

## Status: ✅ COMPLETED (2026-02-07)

## Objective
Implement automatic authorization for the OpenClaw Dashboard by passing the generated gateway token in the WebChat URL.

## Prerequisites
- [x] Task 007: Docker Client Service
- [x] Task 008: Container Provisioner Service
- [x] Task 011: Web UI - Projects Controller

## Implementation Summary

The implementation was already in place:

### 1. Project Model (Already Complete)
- `gateway_token` is auto-generated on project creation via `before_create :generate_gateway_token`
- Token is 64-character hex string: `SecureRandom.hex(32)`
- Token is encrypted in database: `encrypts :gateway_token`

### 2. WebChat URL Method (Already Complete)
```ruby
def webchat_url
  return nil unless container&.host_port
  "http://localhost:#{container.host_port}/?token=#{gateway_token}"
end
```

### 3. Container Provisioning (Already Complete)
- Gateway token is passed as `OPENCLAW_GATEWAY_TOKEN` environment variable
- OpenClaw configuration is written with token-based auth mode

### 4. UI Integration (Already Complete)
- "Open WebChat" button in `projects/show.html.erb` uses `@project.webchat_url`
- URL includes `?token=...` parameter

## Files Involved
- `app/models/project.rb` - Token generation and webchat_url method
- `app/services/containers/provisioner.rb` - Passes token to container
- `app/views/projects/show.html.erb` - Uses tokenized URL

## Verification Results
- ✅ URL includes `?token=` parameter (e.g., `http://localhost:19965/?token=045b4869...`)
- ✅ OpenClaw Dashboard loads successfully with "Health OK" status
- ✅ No "1008 unauthorized" or pairing errors

## Test Cases
- [x] `spec/tasks/task_004_spec.rb`: Generates gateway_token on create
- [x] `spec/tasks/task_004_spec.rb`: webchat_url includes localhost

## Success Criteria - All Met ✅
- [x] The "Open WebChat" link includes the `token` parameter
- [x] The OpenClaw Dashboard loads and successfully connects (no 1008 unauthorized error)
