#!/bin/bash
# OpenSass Auto-Scaling Monitor
# Monitors CPU/memory and launches new EC2 worker nodes when thresholds exceeded.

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
INSTANCE_TYPE="c7i-flex.large"
SECURITY_GROUP="sg-08b831c69c36fc2d6"
KEY_PAIR="${OPENSASS_KEY_PAIR:-opensass}"
SUBNET_ID="${OPENSASS_SUBNET_ID:-subnet-021ca14a683cb6a63}"
MANAGER_IP="172.31.25.82"
SWARM_JOIN_TOKEN_FILE="$SCRIPTS_DIR/swarm-join-token.txt"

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
    --query 'length(Reservations[].Instances[])' \
    --output text 2>/dev/null || echo "0"
}

launch_worker() {
  CURRENT_WORKERS=$(get_worker_count)
  if [ "$CURRENT_WORKERS" -ge "$MAX_WORKERS" ]; then
    log "Already at max workers ($CURRENT_WORKERS/$MAX_WORKERS). Skipping."
    cpu_exceed_count=0
    mem_exceed_count=0
    return
  fi

  log "=== LAUNCHING WORKER === (current: $CURRENT_WORKERS/$MAX_WORKERS)"

  SWARM_TOKEN=$(cat "$SWARM_JOIN_TOKEN_FILE" 2>/dev/null)
  if [ -z "$SWARM_TOKEN" ]; then
    log "ERROR: No swarm join token found"
    return
  fi

  # Write user-data to temp file
  USERDATA_FILE=$(mktemp /tmp/userdata-XXXXXX.sh)
  cat > "$USERDATA_FILE" <<EOF
#!/bin/bash
yum install -y docker
systemctl enable docker && systemctl start docker
dd if=/dev/zero of=/swapfile bs=1M count=2048
chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab
docker pull ghcr.io/openclaw/openclaw:latest
docker swarm join --token ${SWARM_TOKEN} ${MANAGER_IP}:2377
iptables -I DOCKER-USER -s 172.17.0.0/16 -d 169.254.169.254 -j DROP 2>/dev/null || true
EOF

  INSTANCE_ID=$(aws ec2 run-instances \
    --region "$REGION" \
    --image-id "$AMI_ID" \
    --instance-type "$INSTANCE_TYPE" \
    --key-name "$KEY_PAIR" \
    --security-group-ids "$SECURITY_GROUP" \
    --subnet-id "$SUBNET_ID" \
    --user-data "file://$USERDATA_FILE" \
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=opensass-worker-$(date +%s)},{Key=Role,Value=opensass-swarm-worker}]" \
    --query 'Instances[0].InstanceId' \
    --output text 2>&1)

  rm -f "$USERDATA_FILE"

  if [ $? -eq 0 ] && [ -n "$INSTANCE_ID" ] && [[ "$INSTANCE_ID" == i-* ]]; then
    log "Launched worker: $INSTANCE_ID ($INSTANCE_TYPE)"
    cpu_exceed_count=0
    mem_exceed_count=0
    # Wait for worker to join swarm and label it
    log "Waiting for worker to join swarm..."
    for i in $(seq 1 40); do
      NEW_NODE=$(docker node ls --format '{{.ID}} {{.Hostname}}' 2>/dev/null | grep -v "Leader" | grep -v "$(hostname)" | tail -1 | awk '{print $1}')
      if [ -n "$NEW_NODE" ]; then
        docker node update --label-add role=worker "$NEW_NODE" 2>/dev/null
        log "Labeled node $NEW_NODE as worker"
        break
      fi
      sleep 15
    done
    log "Cooldown: 300s"
    sleep 300
  else
    log "ERROR launching worker: $INSTANCE_ID"
  fi
}

log "Auto-scaler started. CPU=${THRESHOLD_CPU}% MEM=${THRESHOLD_MEM}% checks=${CONSECUTIVE_REQUIRED} interval=${CHECK_INTERVAL}s max=${MAX_WORKERS}"

while true; do
  CPU=$(get_cpu_usage 2>/dev/null || echo 0)
  MEM=$(get_mem_usage 2>/dev/null || echo 0)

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

  log "CPU=${CPU}% (${cpu_exceed_count}/${CONSECUTIVE_REQUIRED}) MEM=${MEM}% (${mem_exceed_count}/${CONSECUTIVE_REQUIRED})"

  if [ "$cpu_exceed_count" -ge "$CONSECUTIVE_REQUIRED" ] || [ "$mem_exceed_count" -ge "$CONSECUTIVE_REQUIRED" ]; then
    log "THRESHOLD EXCEEDED!"
    launch_worker
  fi

  sleep "$CHECK_INTERVAL"
done
