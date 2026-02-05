# Task 010: Container Health Monitoring

## Objective
Create health check service and background job.

## Prerequisites
- Task 007, Task 009 completed

## Steps

### 1. Create HealthChecker (`app/services/containers/health_checker.rb`)
```ruby
module Containers
  class HealthChecker < BaseService
    def initialize(container:)
      super()
      @container = container
    end

    private

    def perform
      docker = Docker::Client.instance
      status = docker.status(@container.docker_id)

      health = status[:running] ? 'healthy' : 'unhealthy'

      @container.update!(
        health_status: health,
        last_health_check_at: Time.current
      )

      @result = { status: health, running: status[:running] }
    rescue StandardError => e
      @container.update!(health_status: 'unknown')
      add_error(e.message)
    end
  end
end
```

### 2. Create HealthCheckJob (`app/jobs/container_health_job.rb`)
```ruby
class ContainerHealthJob < ApplicationJob
  queue_as :default

  def perform(container_id)
    container = Container.find_by(id: container_id)
    return unless container&.running?

    Containers::HealthChecker.call(container: container)

    # Reschedule if still running
    self.class.set(wait: 1.minute).perform_later(container_id) if container.reload.running?
  end
end
```

### 3. Create CleanupJob (`app/jobs/container_cleanup_job.rb`)
```ruby
class ContainerCleanupJob < ApplicationJob
  queue_as :low

  def perform
    Container.where(status: 'stopped')
             .where('stopped_at < ?', 7.days.ago)
             .find_each do |container|
      Containers::Destroyer.call(container: container, force: true)
    rescue StandardError => e
      Rails.logger.error("Cleanup failed: #{e.message}")
    end
  end
end
```

## Test Cases (`spec/tasks/task_010_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 010: Health Monitoring', type: :task do
  describe Containers::HealthChecker do
    let(:container) { create(:container, :running) }

    before do
      client = mock_docker_client
      allow(client).to receive(:status).and_return({ running: true, status: 'running' })
    end

    it 'updates health status' do
      result = Containers::HealthChecker.call(container: container)
      expect(result.success?).to be true
      expect(container.reload.health_status).to eq('healthy')
    end

    it 'sets last_health_check_at' do
      Containers::HealthChecker.call(container: container)
      expect(container.reload.last_health_check_at).to be_present
    end

    it 'marks unhealthy when not running' do
      client = mock_docker_client
      allow(client).to receive(:status).and_return({ running: false, status: 'exited' })

      Containers::HealthChecker.call(container: container)
      expect(container.reload.health_status).to eq('unhealthy')
    end
  end

  describe ContainerHealthJob do
    let(:container) { create(:container, :running) }

    before do
      client = mock_docker_client
      allow(client).to receive(:status).and_return({ running: true })
    end

    it 'performs health check' do
      expect { ContainerHealthJob.perform_now(container.id) }
        .to change { container.reload.last_health_check_at }
    end

    it 'reschedules for running containers' do
      expect { ContainerHealthJob.perform_now(container.id) }
        .to have_enqueued_job(ContainerHealthJob)
    end

    it 'does not reschedule for stopped containers' do
      container.update!(status: 'stopped')
      expect { ContainerHealthJob.perform_now(container.id) }
        .not_to have_enqueued_job(ContainerHealthJob)
    end
  end

  describe ContainerCleanupJob do
    it 'removes old stopped containers' do
      old = create(:container, status: 'stopped', stopped_at: 8.days.ago)
      recent = create(:container, status: 'stopped', stopped_at: 1.day.ago)

      client = mock_docker_client
      stub_container_lifecycle(client)

      ContainerCleanupJob.perform_now

      expect(old.reload.status).to eq('removed')
      expect(recent.reload.status).to eq('stopped')
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_010_spec.rb
```
✅ All tests pass
