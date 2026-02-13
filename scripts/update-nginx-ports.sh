#!/bin/bash
# Updates Nginx tenant-ports.conf from the Rails database
# Maps subdomain → backend (ip:port) for local Docker containers and remote workers

set -euo pipefail

export PATH="$HOME/.rbenv/bin:$HOME/.rbenv/shims:$PATH"
cd /home/ec2-user/.openclaw/workspace/opensass
set -a; source .env; set +a
export RAILS_MASTER_KEY=$(cat config/master.key)
export RAILS_ENV=production

CONF="/etc/nginx/tenant-ports.conf"
TMPCONF=$(mktemp)

# Query running projects with their routing info
bin/rails runner '
Project.includes(:container, :worker).where(status: "running").find_each do |p|
  subdomain = "#{p.name.parameterize}-#{p.id}"

  if p.worker&.running? && p.worker.public_ip.present?
    # Remote cloud worker
    puts "\"#{subdomain}.1mins.in\" #{p.worker.public_ip}:18789;"
  elsif p.container && p.container.host_port.present?
    # Local Docker container
    puts "\"#{subdomain}.1mins.in\" 127.0.0.1:#{p.container.host_port};"
  end
end
' > "$TMPCONF" 2>/dev/null

if [ -s "$TMPCONF" ]; then
  sudo cp "$TMPCONF" "$CONF"
  sudo nginx -t && sudo systemctl reload nginx
  echo "Updated: $(cat $CONF)"
else
  # Write empty file to avoid nginx include errors
  echo "# No running projects" | sudo tee "$CONF" > /dev/null
  sudo nginx -t && sudo systemctl reload nginx 2>/dev/null || true
  echo "No running projects found"
fi

rm -f "$TMPCONF"
