#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Start Instance 2: AI Processor Node
# Starts: FastAPI server, health check timer
echo "Starting AI Processor services..."
sudo systemctl start zeustark-ai-processor 2>/dev/null && echo "  ✓ AI Processor started" || echo "  - AI Processor issue"
sudo systemctl start zeustark-health-check.timer 2>/dev/null && echo "  ✓ Health check timer started" || echo "  - Health check timer issue"
sleep 2
echo -n "  AI Processor status: "
curl -sf http://localhost:8000/health > /dev/null 2>&1 && echo "RUNNING" || echo "starting..."
echo "AI Processor services started."
