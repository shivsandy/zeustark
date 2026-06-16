#!/usr/bin/env bash
set -euo pipefail
# ZeusTark - Start Instance 5: Monitoring Node
# Starts: Prometheus, Alertmanager, Node Exporter, Grafana
echo "Starting Monitoring services..."
for svc in prometheus alertmanager node_exporter grafana; do
    sudo systemctl start "$svc" 2>/dev/null && echo "  ✓ ${svc} started" || echo "  - ${svc} issue"
    sleep 1
done
sleep 2
echo "  Status:"
for svc in prometheus alertmanager node_exporter grafana; do
    echo -n "    ${svc}: "; sudo systemctl is-active "$svc" 2>/dev/null
done
echo "Monitoring services started."
echo "  Grafana: http://localhost:3000"
echo "  Prometheus: http://localhost:9090"
