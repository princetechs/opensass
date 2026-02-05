# Task 007: Docker Client Service

## Objective
Create Docker::Client service wrapper for docker-api gem.

## Prerequisites
- Task 001 completed (docker-api gem installed)

## Steps

### 1. Create Docker client (`app/services/docker/client.rb`)
```ruby
require 'docker-api'

module Docker
  class Client
    include Singleton

    def initialize
      @connection = ::Docker::Connection.new(
        OpenSass.config.docker_host, {}
      )
    end

    def create_container(name:, image:, env:, port:, volumes: [])
      ::Docker::Container.create({
        'name' => name,
        'Image' => image,
        'Env' => format_env(env),
        'HostConfig' => {
          'PortBindings' => { '18789/tcp' => [{ 'HostPort' => port.to_s }] },
          'Binds' => volumes,
          'Memory' => parse_memory(OpenSass.config.container_memory_limit),
          'RestartPolicy' => { 'Name' => 'unless-stopped' }
        }
      }, @connection)
    end

    def start(container_id)
      fetch(container_id).start
    end

    def stop(container_id, timeout: 30)
      fetch(container_id).stop('timeout' => timeout)
    end

    def remove(container_id, force: false)
      fetch(container_id).delete(force: force, v: true)
      true
    end

    def status(container_id)
      container = fetch(container_id)
      state = container.info['State']
      { running: state['Running'], status: state['Status'] }
    rescue ::Docker::Error::NotFoundError
      { running: false, status: 'removed' }
    end

    def logs(container_id, tail: 100)
      fetch(container_id).logs(stdout: true, stderr: true, tail: tail)
    end

    def healthy?(container_id)
      status(container_id)[:running]
    end

    def image_exists?(image_name)
      ::Docker::Image.exist?(image_name, {}, @connection)
    end

    def pull_image(image_name)
      ::Docker::Image.create('fromImage' => image_name)
    end

    private

    def fetch(container_id)
      ::Docker::Container.get(container_id, {}, @connection)
    end

    def format_env(env_hash)
      env_hash.map { |k, v| "#{k}=#{v}" }
    end

    def parse_memory(limit)
      case limit.to_s
      when /(\d+)g/i then Regexp.last_match(1).to_i.gigabytes
      when /(\d+)m/i then Regexp.last_match(1).to_i.megabytes
      else 1.gigabyte
      end
    end
  end
end
```

### 2. Create mock for testing (`spec/support/docker_mock.rb`)
```ruby
module DockerMock
  def mock_docker_client
    client = instance_double(Docker::Client)
    allow(Docker::Client).to receive(:instance).and_return(client)
    client
  end

  def stub_container_create(client, container_id: 'abc123')
    container = double('Container', id: container_id, info: { 'Name' => '/test' })
    allow(client).to receive(:create_container).and_return(container)
    container
  end

  def stub_container_lifecycle(client)
    allow(client).to receive(:start).and_return(true)
    allow(client).to receive(:stop).and_return(true)
    allow(client).to receive(:remove).and_return(true)
    allow(client).to receive(:status).and_return({ running: true, status: 'running' })
    allow(client).to receive(:logs).and_return("Log output")
    allow(client).to receive(:healthy?).and_return(true)
  end
end

RSpec.configure do |config|
  config.include DockerMock
end
```

## Test Cases (`spec/tasks/task_007_spec.rb`)
```ruby
require 'rails_helper'

RSpec.describe 'Task 007: Docker Client', type: :task do
  describe Docker::Client do
    it 'is a singleton' do
      expect(Docker::Client).to respond_to(:instance)
    end

    it 'responds to create_container' do
      expect(Docker::Client.instance).to respond_to(:create_container)
    end

    it 'responds to start' do
      expect(Docker::Client.instance).to respond_to(:start)
    end

    it 'responds to stop' do
      expect(Docker::Client.instance).to respond_to(:stop)
    end

    it 'responds to remove' do
      expect(Docker::Client.instance).to respond_to(:remove)
    end

    it 'responds to status' do
      expect(Docker::Client.instance).to respond_to(:status)
    end

    it 'responds to logs' do
      expect(Docker::Client.instance).to respond_to(:logs)
    end

    it 'responds to healthy?' do
      expect(Docker::Client.instance).to respond_to(:healthy?)
    end

    it 'responds to image_exists?' do
      expect(Docker::Client.instance).to respond_to(:image_exists?)
    end
  end

  describe 'DockerMock helper' do
    it 'can mock docker client' do
      client = mock_docker_client
      expect(client).to be_a(RSpec::Mocks::Double)
    end

    it 'can stub container creation' do
      client = mock_docker_client
      container = stub_container_create(client)
      expect(container.id).to eq('abc123')
    end

    it 'can stub lifecycle methods' do
      client = mock_docker_client
      stub_container_lifecycle(client)
      expect(client.start('test')).to be true
      expect(client.stop('test')).to be true
    end
  end
end
```

## Success Criteria
```bash
bundle exec rspec spec/tasks/task_007_spec.rb
```
✅ All tests pass
