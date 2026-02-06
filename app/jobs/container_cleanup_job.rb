# frozen_string_literal: true

class ContainerCleanupJob < ApplicationJob
  queue_as :low

  def perform
    cleanup_old_containers
    cleanup_orphaned_records
  end

  private

  def cleanup_old_containers
    Container.removable.find_each do |container|
      Rails.logger.info("Cleaning up old container: #{container.id}")
      Containers::Destroyer.call(container: container)
    end
  end

  def cleanup_orphaned_records
    Container.where(status: "removed").where("updated_at < ?", 30.days.ago).destroy_all
  end
end
