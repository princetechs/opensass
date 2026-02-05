# Task 016: Background Jobs Setup

## Objective
Configure SolidQueue and create recurring jobs.

## Prerequisites
- Task 010 completed

## Steps

### 1. Configure SolidQueue (`config/solid_queue.yml`)
```yaml
default: &default
  dispatchers:
    - polling_interval: 1
      batch_size: 500
  workers:
    - queues: "*"
      threads: 5
      processes: 1
      polling_interval: 0.1

development:
  <<: *default

production:
  <<: *default
  workers:
    - queues: [default, mailers]
      threads: 5
      processes: 2
    - queues: [low]
      threads: 2
      processes: 1
```

### 2. Create recurring jobs config (`config/recurring.yml`)
```yaml
production:
  health_check:
    class: HealthCheckAllJob
    schedule: every 5 minutes
  cleanup:
    class: ContainerCleanupJob
    schedule: every day at 3am
```

### 3. Create HealthCheckAllJob (`app/jobs/health_check_all_job.rb`)
```ruby
class HealthCheckAllJob < ApplicationJob
  queue_as :default

  def perform
    Container.running.find_each do |container|
      ContainerHealthJob.perform_later(container.id)
    end
  end
end
```

### 4. Update ApplicationJob (`app/jobs/application_job.rb`)
```ruby
class ApplicationJob < ActiveJob::Base
  retry_on StandardError, wait: :polynomially_longer, attempts: 3

  discard_on ActiveRecord::RecordNotFound

  around_perform do |job, block|
    Rails.logger.info "Starting #{job.class.name}"
    block.call
    Rails.logger.info "Completed #{job.class.name}"
  end
end
```

## Test Cases (`spec/tasks/task_016_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 016: Background Jobs', type: :task do
  describe ApplicationJob do
    it 'is the base job class' do
      expect(ContainerHealthJob.superclass).to eq(ApplicationJob)
    end
  end

  describe HealthCheckAllJob do
    it 'enqueues health checks for running containers' do
      running = create(:container, :running)
      stopped = create(:container, status: 'stopped')

      expect {
        HealthCheckAllJob.perform_now
      }.to have_enqueued_job(ContainerHealthJob).with(running.id)
    end

    it 'does not enqueue for stopped containers' do
      stopped = create(:container, status: 'stopped')

      expect {
        HealthCheckAllJob.perform_now
      }.not_to have_enqueued_job(ContainerHealthJob)
    end
  end

  describe ContainerProvisionJob do
    let(:project) { create(:project) }

    before do
      client = mock_docker_client
      stub_container_create(client)
      stub_container_lifecycle(client)
    end

    it 'provisions container' do
      ContainerProvisionJob.perform_now(project.id)
      expect(project.reload.container).to be_present
    end

    it 'auto-starts by default' do
      ContainerProvisionJob.perform_now(project.id)
      expect(project.reload.container.running?).to be true
    end

    it 'can skip auto-start' do
      ContainerProvisionJob.perform_now(project.id, auto_start: false)
      expect(project.reload.container.status).to eq('created')
    end
  end

  describe ContainerCleanupJob do
    before do
      client = mock_docker_client
      stub_container_lifecycle(client)
    end

    it 'cleans old stopped containers' do
      old = create(:container, status: 'stopped', stopped_at: 10.days.ago)
      ContainerCleanupJob.perform_now
      expect(old.reload.status).to eq('removed')
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_016_spec.rb
```
✅ All tests pass
