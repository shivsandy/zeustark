#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Stop Instance 2: AI Processor Node
# Stops: FastAPI server, health check timer
echo "Stopping AI Processor services..."
sudo systemctl stop zeustark-health-check.timer 2>/dev/null && echo "  ✓ Health check timer stopped" || echo "  - Health check timer not running"
sudo systemctl stop zeustark-ai-processor 2>/dev/null && echo "  ✓ AI Processor stopped" || echo "  - AI Processor not running"
echo "AI Processor services stopped."
