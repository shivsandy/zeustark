#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Stop Instance 5: Monitoring Node
# Stops: Prometheus, Grafana, Alertmanager, Node Exporter
echo "Stopping Monitoring services..."
for svc in grafana prometheus alertmanager node_exporter; do
    sudo systemctl stop "$svc" 2>/dev/null && echo "  ✓ ${svc} stopped" || echo "  - ${svc} not running"
done
echo "Monitoring services stopped."
