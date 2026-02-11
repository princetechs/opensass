#!/bin/bash
# OpenSass Auto-Scaling Monitor
# Monitors CPU/memory and launches new EC2 worker nodes when thresholds exceeded.
# Usage: Run as a systemd service or manually. Does NOT run by default.

set -euo pipefail

LOG="/var/log/opensass-autoscale.log"
SCRIPTS_DIR="$(cd "$(dirname "$0")" && pwd)"
THRESHOLD=75
CONSECUTIVE_REQUIRED=3
CHECK_INTERVAL=60

# AWS Config — update these as needed
REGION="ap-south-1"
AMI_ID="ami-0317b0f0a0144b137"
INSTANCE_TYPE="t3.medium"
SECURITY_GROUP="launch-wizard-4"
KEY_PAIR="${OPENSASS_KEY_PAIR:-opensass-key}"  # set via env or default
SUBNET_ID="${OPENSASS_SUBNET_ID:-}"            # optional, uses default if empty
MANAGER_IP="172.31.25.82"
SWARM_JOIN_TOKEN_FILE="$SCRIPTS_DIR/swarm-join-token.txt"

# Counters
cpu_exceed_count=0
mem_exceed_count=0

log() {
  echo "[$(date -u '+%Y-%m-%d %H:%M:%S UTC')] $*" | tee -a "$LOG"
}

get_cpu_usage() {
  # Average CPU usage across all cores (percentage used)
  top -bn1 | grep "Cpu(s)" | awk '{print 100 - $8}' | cut -d. -f1
}

get_mem_usage() {
  free | awk '/Mem:/ {printf "%d", $3/$2 * 100}'
}

launch_worker() {
  log "=== LAUNCHING NEW WORKER NODE ==="

  SWARM_TOKEN=$(cat "$SWARM_JOIN_TOKEN_FILE")

  USER_DATA=$(cat <<'USERDATA'
#!/bin/bash
yum update -y
yum install -y docker
systemctl enable docker
systemctl start docker
USERDATA
)
  # Append swarm join (can't use heredoc variable inside heredoc easily)
  USER_DATA="$USER_DATA
docker swarm join --token $SWARM_TOKEN $MANAGER_IP:2377"

  USER_DATA_B64=$(echo "$USER_DATA" | base64 -w0)

  SUBNET_ARG=""
  if [ -n "$SUBNET_ID" ]; then
    SUBNET_ARG="--subnet-id $SUBNET_ID"
  fi

  INSTANCE_ID=$(aws ec2 run-instances \
    --region "$REGION" \
    --image-id "$AMI_ID" \
    --instance-type "$INSTANCE_TYPE" \
    --key-name "$KEY_PAIR" \
    --security-groups "$SECURITY_GROUP" \
    $SUBNET_ARG \
    --user-data "$USER_DATA_B64" \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=opensass-worker-$(date +%s)},{Key=Role,Value=opensass-swarm-worker}]" \
    --query 'Instances[0].InstanceId' \
    --output text 2>&1)

  if [ $? -eq 0 ]; then
    log "Launched worker instance: $INSTANCE_ID"
    # Reset counters after successful scale-out
    cpu_exceed_count=0
    mem_exceed_count=0
    # Cooldown: wait 5 minutes before checking again
    log "Cooldown: sleeping 300s"
    sleep 300
  else
    log "ERROR launching instance: $INSTANCE_ID"
  fi
}

log "Auto-scaler started. Threshold=${THRESHOLD}%, consecutive=${CONSECUTIVE_REQUIRED}, interval=${CHECK_INTERVAL}s"

while true; do
  CPU=$(get_cpu_usage)
  MEM=$(get_mem_usage)

  if [ "$CPU" -ge "$THRESHOLD" ]; then
    cpu_exceed_count=$((cpu_exceed_count + 1))
  else
    cpu_exceed_count=0
  fi

  if [ "$MEM" -ge "$THRESHOLD" ]; then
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
