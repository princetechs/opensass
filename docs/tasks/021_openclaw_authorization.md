# Task 021: OpenClaw Gateway Authorization

## Objective
Implement automatic authorization for the OpenClaw Dashboard by passing the generated gateway token in the WebChat URL.

## Prerequisites
- Task 007: Docker Client Service
- Task 008: Container Provisioner Service
- Task 011: Web UI - Projects Controller

## Steps
1. **Update Project Model**: Modify `Project#webchat_url` to include the `gateway_token` as a query parameter.
2. **Verify Token Presence**: Ensure the link on the project show page generates a URL in the format `http://localhost:port/?token=...`.
3. **End-to-End Test**: Verify that clicking the link opens the OpenClaw Dashboard without the "unauthorized" error.

## Test Cases
- `spec/models/project_spec.rb`: Should generate a tokenized WebChat URL.
- Integration test: Should access the container with the correct token.

## Success Criteria
- The "Open WebChat" link includes the `token` parameter.
- The OpenClaw Dashboard loads and successfully connects (no 1008 unauthorized error).
