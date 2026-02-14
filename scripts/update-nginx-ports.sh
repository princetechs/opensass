#!/bin/bash
# Updates Nginx tenant-ports.conf from the Rails database
# Call after container provisioning

set -euo pipefail

export PATH="$HOME/.rbenv/bin:$HOME/.rbenv/shims:$PATH"
cd /home/ec2-user/.openclaw/workspace/opensass
set -a; source .env; set +a
export RAILS_MASTER_KEY=$(cat config/master.key)
export RAILS_ENV=production

CONF="/etc/nginx/tenant-ports.conf"
TMPCONF=$(mktemp)

# Query running projects with their container ports
bin/rails runner '
Project.includes(:container).where(status: "running").find_each do |p|
  c = p.container
  next unless c && c.host_port.present?
  subdomain = "#{p.name.parameterize}-#{p.id}"
  puts "\"#{subdomain}.1mins.in\" #{c.host_port};"
end
' > "$TMPCONF" 2>/dev/null

if [ -s "$TMPCONF" ]; then
  sudo cp "$TMPCONF" "$CONF"
  sudo nginx -t && sudo systemctl reload nginx
  echo "Updated: $(cat $CONF)"
else
  echo "No running projects found"
fi

rm -f "$TMPCONF"
