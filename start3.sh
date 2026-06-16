#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Start Instance 3: Queue System Node
# Starts: Redis, Celery Worker, Celery Beat, Flower
echo "Starting Queue System services..."
sudo systemctl start redis 2>/dev/null || sudo systemctl start redis6 2>/dev/null && echo "  ✓ Redis started" || echo "  - Redis issue"
sleep 2
sudo systemctl start zeustark-celery-worker 2>/dev/null && echo "  ✓ Celery Worker started" || echo "  - Celery Worker issue"
sudo systemctl start zeustark-celery-beat 2>/dev/null && echo "  ✓ Celery Beat started" || echo "  - Celery Beat issue"
sudo systemctl start zeustark-flower 2>/dev/null && echo "  ✓ Flower started" || echo "  - Flower issue"
sleep 2
for svc in zeustark-celery-worker zeustark-celery-beat zeustark-flower; do
    echo -n "  ${svc}: "; sudo systemctl is-active "$svc" 2>/dev/null
done
echo "Queue System services started."
