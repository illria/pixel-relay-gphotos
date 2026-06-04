#!/usr/bin/env bash
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Please run as root."
  exit 1
fi

rm -f /usr/local/bin/pixel-relay /usr/local/bin/pixel-relay-menu /usr/local/bin/en
crontab -l 2>/dev/null | grep -v 'pixel-relay run' | grep -v 'pixel_relay.sh run' | crontab - || true

echo "Binaries removed and Pixel Relay cron lines removed."
echo "Config and state are preserved: /etc/pixel-relay.conf and your STATE_DIR."
