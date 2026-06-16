#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Stop Instance 4: SEO Engine Node
# Stops: FastAPI server, Nginx static serving
echo "Stopping SEO Engine services..."
sudo systemctl stop zeustark-seo-health.timer 2>/dev/null && echo "  ✓ Health check timer stopped" || echo "  - Health check timer not running"
sudo systemctl stop zeustark-seo-engine 2>/dev/null && echo "  ✓ SEO Engine stopped" || echo "  - SEO Engine not running"
sudo systemctl stop nginx 2>/dev/null && echo "  ✓ Nginx stopped" || echo "  - Nginx not running"
echo "SEO Engine services stopped."
