# Task 044: Provisioning Progress UI & Warnings Dashboard

## Goal
Show real-time provisioning progress to users instead of a blank "Provisioning..." state. Also display warnings and issues prominently on the project dashboard.

## Requirements

### 1. Provisioning Progress Steps
When a project is being provisioned, the dashboard should show a step-by-step progress indicator:
- Step 1: "Finding the best server for you..." (PlacementScheduler)
- Step 2: "Starting your server..." (Node provisioning / warm start)  
- Step 3: "Installing your AI agent..." (Container creation)
- Step 4: "Configuring channels..." (Config + restart)
- Step 5: "Almost ready..." (Final health check)
- Done → redirect/refresh to running state

### 2. Warnings & Issues on Dashboard
After deployment, show warnings for:
- Invalid/missing Telegram bot token
- Invalid/missing Discord bot token
- No API key configured
- Container health issues
- Any error_message from the container/node

### 3. Implementation
- Add `provision_step` (string) and `provision_log` (text) columns to projects
- Update ContainerProvisionJob to set provision_step at each stage
- Use polling (meta refresh every 3s) on the project show page during provisioning
- Show animated step progress UI with checkmarks for completed steps
- Show warnings as dismissible alert cards above the stats grid

## Files to Change
- `db/migrate/xxx_add_provision_progress_to_projects.rb` (new)
- `app/jobs/container_provision_job.rb` (update steps)
- `app/views/projects/show.html.erb` (progress UI + warnings)
- `app/models/project.rb` (provision_step accessor)
- `spec/tasks/task_044_spec.rb` (tests)
