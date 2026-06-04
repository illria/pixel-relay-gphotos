#!/usr/bin/env bash
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
  echo "Please run as root."
  exit 1
fi

ROOT_DIR="$(cd "$(dirname "$0")" && pwd)"
install -m 0755 "$ROOT_DIR/scripts/pixel-relay" /usr/local/bin/pixel-relay
install -m 0755 "$ROOT_DIR/scripts/pixel-relay-menu" /usr/local/bin/pixel-relay-menu
install -m 0755 "$ROOT_DIR/scripts/en" /usr/local/bin/en

if [ ! -f /etc/pixel-relay.conf ]; then
  install -m 0644 "$ROOT_DIR/config/pixel-relay.conf.example" /etc/pixel-relay.conf
  echo "Created /etc/pixel-relay.conf"
else
  echo "/etc/pixel-relay.conf already exists; not overwritten."
fi

mkdir -p /var/log

echo
cat <<'MSG'
Pixel Relay installed.

Next steps:
  1. Edit /etc/pixel-relay.conf
  2. Run: pixel-relay doctor
  3. Run: en

Important:
  Do not store your Pixel SSH password in the config file. Use SSH key login.
MSG
