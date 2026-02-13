# frozen_string_literal: true

module Cloud
  class AwsProvider < BaseProvider
    def create_server(name:, size:, region:, ssh_public_key:)
      ec2 = aws_ec2_client(region)
      resource = aws_ec2_resource(region)

      # Import SSH key
      key_pair_name = "opensass-#{SecureRandom.hex(8)}"
      ec2.import_key_pair(
        key_name: key_pair_name,
        public_key_material: ssh_public_key
      )

      # Launch instance
      run_params = {
        image_id: cloud_provider.ami_id || default_ami(region),
        instance_type: size,
        key_name: key_pair_name,
        min_count: 1,
        max_count: 1,
        tag_specifications: [{
          resource_type: "instance",
          tags: [
            { key: "Name", value: name },
            { key: "ManagedBy", value: "opensass" }
          ]
        }]
      }

      # Optional VPC settings
      if cloud_provider.subnet_id.present?
        run_params[:network_interfaces] = [{
          device_index: 0,
          subnet_id: cloud_provider.subnet_id,
          associate_public_ip_address: true,
          groups: cloud_provider.security_group_ids
        }]
      elsif cloud_provider.security_group_ids.any?
        run_params[:security_group_ids] = cloud_provider.security_group_ids
      end

      response = ec2.run_instances(run_params)
      instance = response.instances.first

      # Wait for public IP
      ec2.wait_until(:instance_running, instance_ids: [instance.instance_id])
      desc = ec2.describe_instances(instance_ids: [instance.instance_id])
      public_ip = desc.reservations.first.instances.first.public_ip_address

      {
        instance_id: instance.instance_id,
        public_ip: public_ip,
        key_pair_name: key_pair_name
      }
    end

    def destroy_server(instance_id)
      ec2 = aws_ec2_client(cloud_provider.region)
      ec2.terminate_instances(instance_ids: [instance_id])
      true
    rescue Aws::EC2::Errors::InvalidInstanceIDNotFound
      true # Already gone
    end

    def server_status(instance_id)
      ec2 = aws_ec2_client(cloud_provider.region)
      desc = ec2.describe_instances(instance_ids: [instance_id])
      instance = desc.reservations.first&.instances&.first

      return { status: "terminated", public_ip: nil } unless instance

      state = instance.state.name
      {
        status: state, # pending, running, shutting-down, terminated, stopping, stopped
        public_ip: instance.public_ip_address
      }
    rescue Aws::EC2::Errors::InvalidInstanceIDNotFound
      { status: "terminated", public_ip: nil }
    end

    def stop_server(instance_id)
      ec2 = aws_ec2_client(cloud_provider.region)
      ec2.stop_instances(instance_ids: [instance_id])
      true
    end

    def start_server(instance_id)
      ec2 = aws_ec2_client(cloud_provider.region)
      ec2.start_instances(instance_ids: [instance_id])
      true
    end

    private

    def aws_ec2_client(region)
      require "aws-sdk-ec2"
      creds = cloud_provider.parsed_credentials
      opts = { region: region || cloud_provider.region }
      # Only set credentials if provided; otherwise use IAM role
      if creds["access_key_id"].present?
        opts[:access_key_id] = creds["access_key_id"]
        opts[:secret_access_key] = creds["secret_access_key"]
      end
      Aws::EC2::Client.new(opts)
    end

    def aws_ec2_resource(region)
      require "aws-sdk-ec2"
      Aws::EC2::Resource.new(client: aws_ec2_client(region))
    end

    def default_ami(region)
      # Amazon Linux 2023 AMIs by region
      {
        "us-east-1" => "ami-0c02fb55956c7d316",
        "us-west-2" => "ami-0ceecbb0f30a902a6",
        "eu-west-1" => "ami-0d71ea30463e0ff8d",
        "eu-central-1" => "ami-0faab6bdbac9486fb",
        "ap-south-1" => "ami-0f58b397bc5c1f2e8"
      }.fetch(region, "ami-0c02fb55956c7d316")
    end
  end
end
