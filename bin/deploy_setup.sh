#!/bin/bash

# opensass Deployment Setup Script
# This script helps set up the environment variables required for Kamal deployment.

set -e

echo "🚀 OpenSass Deployment Setup"
echo "============================="

# Function to prompt for input if variable is not set
prompt_for_var() {
  local var_name=$1
  local prompt_text=$2
  local current_value=${!var_name}

  if [ -z "$current_value" ]; then
    read -p "$prompt_text: " input_value
    if [ -n "$input_value" ]; then
      export $var_name="$input_value"
      echo "$var_name set."
    else
      echo "Error: $var_name is required."
      exit 1
    fi
  else
    echo "$var_name is already set to '$current_value'"
  fi
}

# 1. Registry Configuration
echo ""
echo "📦 Docker Registry Configuration"
prompt_for_var "KAMAL_REGISTRY_USERNAME" "Enter your Docker Registry Username (e.g., your-dockerhub-user)"
prompt_for_var "KAMAL_REGISTRY_PASSWORD" "Enter your Docker Registry Password/Token"

# 2. Server Configuration
echo ""
echo "🖥️  Server Configuration"
prompt_for_var "KAMAL_SERVERS" "Enter the IP address of your EC2 instance"
prompt_for_var "KAMAL_HOST_DOMAIN" "Enter the Domain Name for your app (or IP if no domain)"

# 3. App Secrets
echo ""
echo "asd  Application Secrets"
if [ -z "$RAILS_MASTER_KEY" ]; then
  if [ -f "config/master.key" ]; then
    export RAILS_MASTER_KEY=$(cat config/master.key)
    echo "RAILS_MASTER_KEY loaded from config/master.key"
  else
    prompt_for_var "RAILS_MASTER_KEY" "Enter your RAILS_MASTER_KEY"
  fi
fi

prompt_for_var "POSTGRES_PASSWORD" "Enter a secure password for the Production Database"

# 4. Image Name Construction
export KAMAL_REGISTRY_IMAGE="$KAMAL_REGISTRY_USERNAME/opensass"
echo ""
echo "🐳 Image will be: $KAMAL_REGISTRY_IMAGE"

# 5. Write to .env.kamal (optional, for convenience)
echo ""
read -p "Do you want to save these to .env.kamal for future use? (y/n) " save_env
if [[ "$save_env" == "y" || "$save_env" == "Y" ]]; then
  cat <<EOF > .env.kamal
KAMAL_REGISTRY_USERNAME=$KAMAL_REGISTRY_USERNAME
KAMAL_REGISTRY_PASSWORD=$KAMAL_REGISTRY_PASSWORD
KAMAL_SERVERS=$KAMAL_SERVERS
KAMAL_HOST_DOMAIN=$KAMAL_HOST_DOMAIN
RAILS_MASTER_KEY=$RAILS_MASTER_KEY
POSTGRES_PASSWORD=$POSTGRES_PASSWORD
KAMAL_REGISTRY_IMAGE=$KAMAL_REGISTRY_IMAGE
EOF
  echo "✅ Saved to .env.kamal. DO NOT COMMIT THIS FILE."
fi

echo ""
echo "🎉 Setup Complete!"
echo "To deploy, run:"
echo "  source .env.kamal"
echo "  kamal setup"
