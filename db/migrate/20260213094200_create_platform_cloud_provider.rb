# frozen_string_literal: true

class CreatePlatformCloudProvider < ActiveRecord::Migration[7.1]
  def up
    CloudProvider.find_or_create_by!(name: "AWS Platform", tenant_id: nil) do |cp|
      cp.provider_type = "aws"
      cp.region = "ap-south-1"
      cp.api_credentials = "{}"
      cp.config = {
        "ami_id" => "ami-0317b0f0a0144b137",
        "security_group_ids" => ["sg-08b831c69c36fc2d6"],
        "subnet_id" => "subnet-021ca14a683cb6a63",
        "key_pair_name" => "opensass"
      }
      cp.active = true
    end
  end

  def down
    CloudProvider.find_by(name: "AWS Platform", tenant_id: nil)&.destroy
  end
end
