# Task 009: Container Lifecycle Services

## Objective
Create Launcher and Stopper services for container lifecycle.

## Prerequisites
- Task 007, Task 008 completed

## Steps

### 1. Create Launcher (`app/services/containers/launcher.rb`)
```ruby
module Containers
  class Launcher < BaseService
    def initialize(container:, restart: false)
      super()
      @container = container
      @restart = restart
    end

    private

    def perform
      docker = Docker::Client.instance
      docker.stop(@container.docker_id) if @restart && @container.running?
      docker.start(@container.docker_id)

      @container.start! if @container.may_start?
      @container.project.start! if @container.project.may_start?

      @result = @container.reload
    end
  end
end
```

### 2. Create Stopper (`app/services/containers/stopper.rb`)
```ruby
module Containers
  class Stopper < BaseService
    def initialize(container:, timeout: 30)
      super()
      @container = container
      @timeout = timeout
    end

    private

    def perform
      Docker::Client.instance.stop(@container.docker_id, timeout: @timeout)

      @container.stop! if @container.may_stop?
      @container.project.stop! if @container.project.may_stop?

      @result = @container.reload
    end
  end
end
```

### 3. Create Destroyer (`app/services/containers/destroyer.rb`)
```ruby
module Containers
  class Destroyer < BaseService
    def initialize(container:, force: false)
      super()
      @container = container
      @force = force
    end

    private

    def perform
      Docker::Client.instance.stop(@container.docker_id) if @container.running?
      Docker::Client.instance.remove(@container.docker_id, force: @force)
      @container.remove! if @container.may_remove?
      @result = true
    rescue ::Docker::Error::NotFoundError
      @result = true  # Already removed
    end
  end
end
```

## Test Cases (`spec/tasks/task_009_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 009: Container Lifecycle', type: :task do
  let(:project) { create(:project, :with_container) }
  let(:container) { project.container }

  before do
    client = mock_docker_client
    stub_container_lifecycle(client)
  end

  describe Containers::Launcher do
    it 'starts container' do
      result = Containers::Launcher.call(container: container)
      expect(result.success?).to be true
      expect(container.reload.running?).to be true
    end

    it 'updates project status' do
      project.update!(status: 'provisioning')
      Containers::Launcher.call(container: container)
      expect(project.reload.running?).to be true
    end

    it 'can restart running container' do
      container.update!(status: 'running')
      result = Containers::Launcher.call(container: container, restart: true)
      expect(result.success?).to be true
    end
  end

  describe Containers::Stopper do
    before { container.update!(status: 'running') }

    it 'stops container' do
      result = Containers::Stopper.call(container: container)
      expect(result.success?).to be true
      expect(container.reload.stopped?).to be true
    end

    it 'updates project status' do
      project.update!(status: 'running')
      Containers::Stopper.call(container: container)
      expect(project.reload.stopped?).to be true
    end
  end

  describe Containers::Destroyer do
    it 'removes container' do
      result = Containers::Destroyer.call(container: container)
      expect(result.success?).to be true
    end

    it 'handles already removed container' do
      client = mock_docker_client
      allow(client).to receive(:stop).and_raise(::Docker::Error::NotFoundError)
      allow(client).to receive(:remove).and_raise(::Docker::Error::NotFoundError)

      result = Containers::Destroyer.call(container: container)
      expect(result.success?).to be true
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_009_spec.rb
```
✅ All tests pass
