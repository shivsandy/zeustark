#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Start Instance 1: Gateway Node
# Starts: Nginx, Fail2Ban, UFW
echo "Starting Gateway services..."
sudo ufw --force enable 2>/dev/null && echo "  ✓ UFW enabled" || echo "  - UFW issue"
sudo systemctl start fail2ban 2>/dev/null && echo "  ✓ Fail2Ban started" || echo "  - Fail2Ban issue"
sudo nginx -t 2>/dev/null && sudo systemctl start nginx 2>/dev/null && echo "  ✓ Nginx started" || echo "  - Nginx issue"
echo -n "  Nginx status: "; sudo systemctl is-active nginx 2>/dev/null
echo -n "  Fail2Ban status: "; sudo systemctl is-active fail2ban 2>/dev/null
echo "Gateway services started."
