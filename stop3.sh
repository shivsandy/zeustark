#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Stop Instance 3: Queue System Node
# Stops: Celery Worker, Celery Beat, Flower, Redis
echo "Stopping Queue System services..."
sudo systemctl stop zeustark-celery-worker 2>/dev/null && echo "  ✓ Celery Worker stopped" || echo "  - Celery Worker not running"
sudo systemctl stop zeustark-celery-beat 2>/dev/null && echo "  ✓ Celery Beat stopped" || echo "  - Celery Beat not running"
sudo systemctl stop zeustark-flower 2>/dev/null && echo "  ✓ Flower stopped" || echo "  - Flower not running"
sudo systemctl stop redis 2>/dev/null || sudo systemctl stop redis6 2>/dev/null && echo "  ✓ Redis stopped" || echo "  - Redis not running"
echo "Queue System services stopped."
