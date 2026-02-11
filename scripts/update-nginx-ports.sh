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

# Query running projects with their subdomains and ports from Rails
rails runner '
Project.joins(:container).where(containers: { status: "running" }).find_each do |p|
  c = p.container
  next unless c.port.present? && p.subdomain.present?
  puts "#{p.subdomain} #{c.port}"
end
' 2>/dev/null | while read -r subdomain port; do
  cat >> "$TMPCONF" <<EOF
server {
    listen 80;
    server_name ${subdomain}.opensass.live;

    location / {
        proxy_pass http://127.0.0.1:${port};
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
        proxy_set_header X-Forwarded-For \$proxy_add_x_forwarded_for;
        proxy_set_header X-Forwarded-Proto \$scheme;
        proxy_http_version 1.1;
        proxy_set_header Upgrade \$http_upgrade;
        proxy_set_header Connection "upgrade";
    }
}
EOF
done

# Only update if content changed
if ! diff -q "$TMPCONF" "$CONF" &>/dev/null 2>&1; then
  sudo cp "$TMPCONF" "$CONF"
  sudo nginx -t && sudo systemctl reload nginx
  echo "Nginx tenant-ports.conf updated and reloaded"
else
  echo "No changes to tenant-ports.conf"
fi

rm -f "$TMPCONF"
