#!/bin/bash
# OpenSass Auto-Scaling Monitor
# Monitors CPU/memory and launches new EC2 worker nodes when thresholds exceeded.
# Usage: Run as a systemd service or manually.

set -euo pipefail

LOG="/var/log/opensass-autoscale.log"
SCRIPTS_DIR="$(cd "$(dirname "$0")" && pwd)"
THRESHOLD_CPU=75
THRESHOLD_MEM=80
CONSECUTIVE_REQUIRED=3
CHECK_INTERVAL=30
MAX_WORKERS=3

# AWS Config
REGION="ap-south-1"
AMI_ID="ami-0317b0f0a0144b137"
INSTANCE_TYPE="t3.medium"
SECURITY_GROUP="sg-08b831c69c36fc2d6"
KEY_PAIR="${OPENSASS_KEY_PAIR:-opensass}"
SUBNET_ID="${OPENSASS_SUBNET_ID:-subnet-021ca14a683cb6a63}"
MANAGER_IP="172.31.25.82"
SWARM_JOIN_TOKEN_FILE="$SCRIPTS_DIR/swarm-join-token.txt"
IAM_PROFILE="${OPENSASS_IAM_PROFILE:-}"

# Counters
cpu_exceed_count=0
mem_exceed_count=0

log() {
  echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] $*"
}

get_cpu_usage() {
  top -bn1 | grep "Cpu(s)" | awk '{print 100 - $8}' | cut -d. -f1
}

get_mem_usage() {
  free | awk '/Mem:/ {printf "%d", $3/$2 * 100}'
}

get_worker_count() {
  aws ec2 describe-instances \
    --region "$REGION" \
    --filters "Name=tag:Role,Values=opensass-swarm-worker" "Name=instance-state-name,Values=running,pending" \
    --query 'Reservations[].Instances[].InstanceId' \
    --output text 2>/dev/null | wc -w
}

launch_worker() {
  # Check max workers limit
  CURRENT_WORKERS=$(get_worker_count)
  if [ "$CURRENT_WORKERS" -ge "$MAX_WORKERS" ]; then
    log "Already at max workers ($CURRENT_WORKERS/$MAX_WORKERS). Skipping launch."
    cpu_exceed_count=0
    mem_exceed_count=0
    return
  fi

  log "=== LAUNCHING NEW WORKER NODE === (current workers: $CURRENT_WORKERS/$MAX_WORKERS)"

  SWARM_TOKEN=$(cat "$SWARM_JOIN_TOKEN_FILE")

  USER_DATA=$(cat <<USERDATA
#!/bin/bash
set -e

# Install Docker
yum update -y
yum install -y docker
systemctl enable docker
systemctl start docker

# Add 2GB swap
dd if=/dev/zero of=/swapfile bs=1M count=2048
chmod 600 /swapfile
mkswap /swapfile
swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab

# Configure Docker daemon for container defaults
cat > /etc/docker/daemon.json <<'EOF'
{
  "default-ulimits": {
    "nofile": { "Name": "nofile", "Hard": 65536, "Soft": 65536 }
  },
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "10m",
    "max-file": "3"
  }
}
EOF
systemctl restart docker

# Join swarm
docker swarm join --token $SWARM_TOKEN $MANAGER_IP:2377

# Block EC2 metadata for containers (security)
iptables -I DOCKER-USER -s 172.17.0.0/16 -d 169.254.169.254 -j DROP
iptables-save > /etc/sysconfig/iptables
USERDATA
)

  USER_DATA_B64=$(echo "$USER_DATA" | base64 -w0)

  IAM_ARG=""
  if [ -n "$IAM_PROFILE" ]; then
    IAM_ARG="--iam-instance-profile Name=$IAM_PROFILE"
  fi

  SUBNET_ARG=""
  if [ -n "$SUBNET_ID" ]; then
    SUBNET_ARG="--subnet-id $SUBNET_ID"
  fi

  INSTANCE_ID=$(aws ec2 run-instances \
    --region "$REGION" \
    --image-id "$AMI_ID" \
    --instance-type "$INSTANCE_TYPE" \
    --key-name "$KEY_PAIR" \
    --security-group-ids "$SECURITY_GROUP" \
    $SUBNET_ARG \
    $IAM_ARG \
    --user-data "$USER_DATA_B64" \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=opensass-worker-$(date +%s)},{Key=Role,Value=opensass-swarm-worker}]" \
    --query 'Instances[0].InstanceId' \
    --output text 2>&1)

  if [ $? -eq 0 ]; then
    log "Launched worker instance: $INSTANCE_ID (type: $INSTANCE_TYPE)"
    cpu_exceed_count=0
    mem_exceed_count=0
    # Cooldown: wait 5 minutes before checking again
    log "Cooldown: sleeping 300s"
    sleep 300
  else
    log "ERROR launching instance: $INSTANCE_ID"
  fi
}

log "Auto-scaler started. CPU threshold=${THRESHOLD_CPU}%, MEM threshold=${THRESHOLD_MEM}%, consecutive=${CONSECUTIVE_REQUIRED}, interval=${CHECK_INTERVAL}s, max_workers=${MAX_WORKERS}"

while true; do
  CPU=$(get_cpu_usage)
  MEM=$(get_mem_usage)

  if [ "$CPU" -ge "$THRESHOLD_CPU" ]; then
    cpu_exceed_count=$((cpu_exceed_count + 1))
  else
    cpu_exceed_count=0
  fi

  if [ "$MEM" -ge "$THRESHOLD_MEM" ]; then
    mem_exceed_count=$((mem_exceed_count + 1))
  else
    mem_exceed_count=0
  fi

  log "CPU=${CPU}% (exceed: ${cpu_exceed_count}/${CONSECUTIVE_REQUIRED}) MEM=${MEM}% (exceed: ${mem_exceed_count}/${CONSECUTIVE_REQUIRED})"

  if [ "$cpu_exceed_count" -ge "$CONSECUTIVE_REQUIRED" ] || [ "$mem_exceed_count" -ge "$CONSECUTIVE_REQUIRED" ]; then
    log "THRESHOLD EXCEEDED for ${CONSECUTIVE_REQUIRED} consecutive checks!"
    launch_worker
  fi

  sleep "$CHECK_INTERVAL"
done
