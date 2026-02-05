# Task 008: Container Provisioner Service

## Objective
Create service to provision Docker containers for projects.

## Prerequisites
- Task 004, Task 007 completed

## Steps

### 1. Create PortAllocator (`app/services/containers/port_allocator.rb`)
```ruby
module Containers
  class PortAllocator
    def self.allocate
      range = OpenSass.config.port_range
      used = Container.where.not(host_port: nil).pluck(:host_port)
      available = range.to_a - used
      raise "No available ports" if available.empty?
      available.sample
    end
  end
end
```

### 2. Create Provisioner (`app/services/containers/provisioner.rb`)
```ruby
module Containers
  class Provisioner < BaseService
    def initialize(project:)
      super()
      @project = project
    end

    private

    def perform
      return add_error('Container exists') if @project.container.present?

      port = PortAllocator.allocate
      name = "openclaw-#{@project.tenant.subdomain}-#{@project.id}"

      docker = Docker::Client.instance
      docker_container = docker.create_container(
        name: name,
        image: OpenSass.config.openclaw_image,
        env: build_env,
        port: port,
        volumes: ["opensass-#{@project.id}:/home/node/.openclaw"]
      )

      @result = @project.create_container!(
        docker_id: docker_container.id,
        docker_name: name,
        image: OpenSass.config.openclaw_image,
        host_port: port,
        status: 'created'
      )

      @project.provision! if @project.may_provision?
    end

    def build_env
      env = {
        'OPENCLAW_GATEWAY_TOKEN' => @project.gateway_token,
        'OPENCLAW_GATEWAY_HOST' => '0.0.0.0',
        'OPENCLAW_GATEWAY_PORT' => '18789'
      }
      @project.llm_configs.enabled.each do |c|
        env["#{c.provider.upcase}_API_KEY"] = c.api_key
      end
      env
    end
  end
end
```

## Test Cases (`spec/tasks/task_008_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 008: Container Provisioner', type: :task do
  describe Containers::PortAllocator do
    it 'allocates a port in range' do
      port = Containers::PortAllocator.allocate
      expect(OpenSass.config.port_range).to cover(port)
    end

    it 'excludes used ports' do
      create(:container, host_port: 19000)
      10.times do
        port = Containers::PortAllocator.allocate
        expect(port).not_to eq(19000)
      end
    end
  end

  describe Containers::Provisioner do
    let(:project) { create(:project) }

    before do
      client = mock_docker_client
      container = stub_container_create(client)
      stub_container_lifecycle(client)
    end

    it 'creates container for project' do
      result = Containers::Provisioner.call(project: project)
      expect(result.success?).to be true
      expect(project.reload.container).to be_present
    end

    it 'sets container status to created' do
      result = Containers::Provisioner.call(project: project)
      expect(result.data.status).to eq('created')
    end

    it 'allocates a port' do
      result = Containers::Provisioner.call(project: project)
      expect(result.data.host_port).to be_present
    end

    it 'fails if container already exists' do
      create(:container, project: project)
      result = Containers::Provisioner.call(project: project)
      expect(result.failure?).to be true
    end

    it 'transitions project to provisioning' do
      Containers::Provisioner.call(project: project)
      expect(project.reload.provisioning?).to be true
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_008_spec.rb
```
✅ All tests pass
