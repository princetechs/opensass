# frozen_string_literal: true

require "securerandom"
require_relative "./base_provider"

module StackOrchestrator
  module Cloud
    class AwsProvider < BaseProvider
      def create_server(name:, size:, region:, ssh_public_key:)
        require "aws-sdk-ec2"

        ec2 = Aws::EC2::Client.new(aws_options(region))
        key_name = "stack-orchestrator-#{SecureRandom.hex(6)}"
        ec2.import_key_pair(key_name: key_name, public_key_material: ssh_public_key)

        params = {
          image_id: config.fetch("ami_id"),
          instance_type: size,
          key_name: key_name,
          min_count: 1,
          max_count: 1,
          tag_specifications: [{ resource_type: "instance", tags: [{ key: "Name", value: name }, { key: "ManagedBy", value: "stack-orchestrator" }] }]
        }
        if Array(config["security_group_ids"]).any?
          params[:security_group_ids] = Array(config["security_group_ids"])
        end
        if config["subnet_id"].to_s != ""
          params[:subnet_id] = config["subnet_id"]
        end

        response = ec2.run_instances(params)
        instance_id = response.instances.first.instance_id
        ec2.wait_until(:instance_running, instance_ids: [instance_id])
        desc = ec2.describe_instances(instance_ids: [instance_id])
        instance = desc.reservations.first.instances.first
        {
          instance_id: instance_id,
          public_ip: instance.public_ip_address,
          private_ip: instance.private_ip_address,
          metadata: { "keyName" => key_name }
        }
      end

      def destroy_server(instance_id)
        require "aws-sdk-ec2"
        Aws::EC2::Client.new(aws_options(config["region"])).terminate_instances(instance_ids: [instance_id])
        true
      rescue StandardError
        true
      end

      def server_status(instance_id)
        require "aws-sdk-ec2"
        ec2 = Aws::EC2::Client.new(aws_options(config["region"]))
        desc = ec2.describe_instances(instance_ids: [instance_id])
        instance = desc.reservations.first&.instances&.first
        return { status: "terminated", public_ip: nil } unless instance

        { status: instance.state.name, public_ip: instance.public_ip_address }
      end

      private

      def aws_options(region)
        opts = { region: region || config.fetch("region") }
        opts[:access_key_id] = config["access_key_id"] if config["access_key_id"]
        opts[:secret_access_key] = config["secret_access_key"] if config["secret_access_key"]
        opts
      end
    end
  end
end
