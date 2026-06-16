#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Start Instance 4: SEO Engine Node
# Starts: FastAPI server, health timer, Nginx static server
echo "Starting SEO Engine services..."
sudo systemctl start zeustark-seo-engine 2>/dev/null && echo "  ✓ SEO Engine started" || echo "  - SEO Engine issue"
sudo systemctl start zeustark-seo-health.timer 2>/dev/null && echo "  ✓ Health timer started" || echo "  - Health timer issue"
sudo nginx -t 2>/dev/null && sudo systemctl start nginx 2>/dev/null && echo "  ✓ Nginx started" || echo "  - Nginx issue"
sleep 2
echo -n "  SEO Engine status: "
curl -sf http://localhost:9000/health > /dev/null 2>&1 && echo "RUNNING" || echo "starting..."
echo "SEO Engine services started."
