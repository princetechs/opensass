# Task 022: Web Terminal Access

## Objective
Implement a browser-based interactive terminal for OpenClaw containers, allowing users to execute commands inside their instances directly from the project dashboard.

## Prerequisites
- [x] Task 007: Docker Client Service
- [x] Task 011: Web UI - Projects Controller
- [x] Task 017: Multi-Tenant Scoping

## Implementation Steps

### Backend: ActionCable Channel
1. Create `app/channels/web_terminal_channel.rb`
2. Implement `subscribed` method:
   - Authenticate user
   - Verify project ownership/access
   - Stream from `Containers::TerminalService`
3. Implement `receive(data)`:
   - Forward stdin to the running Docker exec session

### Backend: Terminal Service
1. Create `app/services/containers/terminal_service.rb`
2. Use `Docker::Container#exec` with options:
   - `tty: true`
   - `stdin: true`
   - `stdout: true`
   - `stderr: true`
3. Manage threading to read stdout/stderr simultaneously and broadcast to ActionCable

### Frontend: Stimulus Controller
1. Add `xterm` and `xterm-addon-fit` via importmap or yarn
2. Create `app/javascript/controllers/terminal_controller.js`
3. Initialize xterm.js instance
4. Connect to ActionCable channel
5. Handle resize events

### UI Integration
1. Update `app/views/projects/show.html.erb`
2. Add "Terminal" tab or modal
3. Secure the endpoint with Pundit policies

## Test Cases
- [ ] `spec/channels/web_terminal_channel_spec.rb`: Tests connection authorization and stream handling
- [ ] `spec/services/containers/terminal_service_spec.rb`: Tests Docker API interaction (mocked)
- [ ] `spec/system/web_terminal_spec.rb`: Browser test verifying terminal loads (if possible to mock exec)

## Success Criteria
- User can view a terminal window on the project page
- Typing commands (e.g., `ls`, `top`) shows output from the container
- Terminal resizes correctly
- Only authorized users can access the terminal
