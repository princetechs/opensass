# frozen_string_literal: true

namespace :tasks do
  desc "Show status of all tasks"
  task status: :environment do
    task_dir = Rails.root.join('docs/tasks')
    spec_dir = Rails.root.join('spec/tasks')

    puts "\n" + "=" * 60
    puts "OpenClawSaaS Task Status"
    puts "=" * 60 + "\n\n"

    Dir.glob(task_dir.join('*.md')).sort.each do |file|
      next if File.basename(file) == 'README.md'

      task_name = File.basename(file, '.md')
      task_num = task_name.split('_').first
      spec_file = spec_dir.join("task_#{task_num}_spec.rb")

      status = if File.exist?(spec_file)
        result = system("bundle exec rspec #{spec_file} --format progress 2>/dev/null")
        result ? "✅ PASS" : "❌ FAIL"
      else
        "⏳ PENDING"
      end

      title = task_name.gsub(/^\d+_/, '').gsub('_', ' ').titleize
      puts "  #{task_name}: #{title.ljust(30)} #{status}"
    end

    puts "\n" + "=" * 60 + "\n"
  end

  desc "Run next pending task"
  task next: :environment do
    task_dir = Rails.root.join('docs/tasks')
    spec_dir = Rails.root.join('spec/tasks')

    next_task = Dir.glob(task_dir.join('*.md')).sort.find do |file|
      next if File.basename(file) == 'README.md'

      task_name = File.basename(file, '.md')
      task_num = task_name.split('_').first
      spec_file = spec_dir.join("task_#{task_num}_spec.rb")

      if File.exist?(spec_file)
        !system("bundle exec rspec #{spec_file} --format progress 2>/dev/null")
      else
        true
      end
    end

    if next_task
      puts "\n📋 Next task: #{File.basename(next_task, '.md')}"
      puts "\nOpen this file for instructions:"
      puts "  #{next_task}\n\n"
    else
      puts "\n🎉 All tasks completed!"
    end
  end

  desc "Run specific task tests"
  task :test, [:task_number] => :environment do |_, args|
    task_num = args[:task_number].to_s.rjust(3, '0')
    spec_pattern = Rails.root.join("spec/tasks/#{task_num}*_spec.rb")
    spec_files = Dir.glob(spec_pattern)

    if spec_files.empty?
      puts "No spec files found for task #{task_num}"
      exit 1
    end

    system("bundle exec rspec #{spec_files.join(' ')}")
  end

  desc "Run all task tests in order"
  task all: :environment do
    spec_dir = Rails.root.join('spec/tasks')
    spec_files = Dir.glob(spec_dir.join('task_*_spec.rb')).sort

    spec_files.each do |spec_file|
      task_name = File.basename(spec_file, '_spec.rb')
      puts "\n" + "=" * 40
      puts "Running: #{task_name}"
      puts "=" * 40

      success = system("bundle exec rspec #{spec_file}")

      unless success
        puts "\n❌ Task #{task_name} failed! Fix before continuing."
        exit 1
      end
    end

    puts "\n🎉 All tasks passed!"
  end
end
