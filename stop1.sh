#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Stop Instance 1: Gateway Node
# Stops: Nginx, Fail2Ban, UFW
echo "Stopping Gateway services..."
sudo systemctl stop nginx 2>/dev/null && echo "  ✓ Nginx stopped" || echo "  - Nginx not running"
sudo systemctl stop fail2ban 2>/dev/null && echo "  ✓ Fail2Ban stopped" || echo "  - Fail2Ban not running"
sudo ufw --force disable 2>/dev/null && echo "  ✓ UFW disabled" || echo "  - UFW not active"
echo "Gateway services stopped."
