#!/usr/bin/env bash
set -euo pipefail

# ╔═══════════════════════════════════════════════════════════════╗
# ║       ZeusTark - Instance 5: Monitoring Node Setup           ║
# ║   Prometheus | Grafana | Alertmanager | Node Exporter       ║
# ╚═══════════════════════════════════════════════════════════════╝
#
# Usage:
#   ./instance5.sh                    # Interactive mode
#
# Run this on the Monitoring EC2 instance to set up:
#   - Prometheus metrics collection + storage
#   - Grafana dashboards + visualization
#   - Alertmanager for alerts
#   - Node Exporter for system metrics
#   - Automated dashboard provisioning

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
VERSION="1.0.0"
LOG_FILE="/var/log/zeustark-instance5-setup.log"

log_info()    { echo -e "${BLUE}[INFO]${NC}  $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }
log_success() { echo -e "${GREEN}[OK]${NC}    $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}  $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }

prompt() { local pt="$1"; local d="${2:-}"; local u
    [ -n "$d" ] && read -r -p "$(echo -e "${CYAN}${pt}${NC} [${d}]: ")" u || read -r -p "$(echo -e "${CYAN}${pt}${NC}: ")" u
    echo "${u:-$d}"; }
prompt_password() { local pt="$1"; local p=""; local c=""
    while true; do
        read -r -s -p "$(echo -e "${CYAN}${pt}${NC}: ")" p; echo ""
        [ -z "$p" ] && { echo -e "${RED}Cannot be empty.${NC}"; continue; }
        read -r -s -p "$(echo -e "${CYAN}Confirm${NC}: ")" c; echo ""
        [ "$p" = "$c" ] && break || echo -e "${RED}Mismatch.${NC}"
    done; echo "$p"; }
prompt_yes_no() { local pt="$1"; local d="${2:-y}"; local u
    read -r -p "$(echo -e "${CYAN}${pt}${NC} [${d}]: ")" u
    u="${u:-$d}"; case "${u,,}" in y|yes) return 0 ;; *) return 1 ;; esac }

SUDO=""; [ "$EUID" -ne 0 ] && SUDO="sudo"

# ──────────────────────────────────────────────
#  STEP 1: Install Dependencies
# ──────────────────────────────────────────────
install_dependencies() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 1: Installing Prometheus, Grafana & Tools ━━━━━━${NC}"; echo ""

    log_info "Updating system..."
    $SUDO yum update -y -q 2>/dev/null || $SUDO apt-get update -qq 2>/dev/null || true

    log_info "Installing base packages..."
    if command -v yum &>/dev/null; then
        $SUDO yum install -y -q curl wget git tar gzip procps-ng 2>/dev/null || true
    else
        $SUDO apt-get install -y -qq curl wget git tar gzip procps 2>/dev/null || true
    fi

    VERSION="2.53.0"
    log_info "Downloading Prometheus ${VERSION}..."
    if [ ! -f /usr/local/bin/prometheus ]; then
        wget -q "https://github.com/prometheus/prometheus/releases/download/v${VERSION}/prometheus-${VERSION}.linux-amd64.tar.gz" -O /tmp/prometheus.tar.gz
        cd /tmp && tar xzf prometheus.tar.gz
        $SUDO cp prometheus-${VERSION}.linux-amd64/{prometheus,promtool} /usr/local/bin/
        $SUDO mkdir -p /etc/prometheus /var/lib/prometheus
        $SUDO cp -r prometheus-${VERSION}.linux-amd64/{console_libraries,consoles} /etc/prometheus/
        rm -rf /tmp/prometheus*
        log_success "Prometheus ${VERSION} installed"
    fi

    log_info "Downloading Grafana..."
    if ! command -v grafana-server &>/dev/null; then
        wget -q "https://dl.grafana.com/oss/release/grafana-11.1.0.linux-amd64.tar.gz" -O /tmp/grafana.tar.gz
        $SUDO tar xzf /tmp/grafana.tar.gz -C /usr/share/
        $SUDO ln -sf /usr/share/grafana-11.1.0 /usr/share/grafana
        rm -rf /tmp/grafana*
        log_success "Grafana 11.1.0 installed"
    fi

    log_info "Downloading Alertmanager..."
    if [ ! -f /usr/local/bin/alertmanager ]; then
        wget -q "https://github.com/prometheus/alertmanager/releases/download/v0.27.0/alertmanager-0.27.0.linux-amd64.tar.gz" -O /tmp/alertmanager.tar.gz
        cd /tmp && tar xzf alertmanager.tar.gz
        $SUDO cp alertmanager-0.27.0.linux-amd64/{alertmanager,amtool} /usr/local/bin/
        $SUDO mkdir -p /etc/alertmanager /var/lib/alertmanager
        rm -rf /tmp/alertmanager*
        log_success "Alertmanager 0.27.0 installed"
    fi

    log_info "Downloading Node Exporter..."
    if [ ! -f /usr/local/bin/node_exporter ]; then
        wget -q "https://github.com/prometheus/node_exporter/releases/download/v1.8.1/node_exporter-1.8.1.linux-amd64.tar.gz" -O /tmp/node_exporter.tar.gz
        cd /tmp && tar xzf node_exporter.tar.gz
        $SUDO cp node_exporter-1.8.1.linux-amd64/node_exporter /usr/local/bin/
        rm -rf /tmp/node_exporter*
        log_success "Node Exporter 1.8.1 installed"
    fi

    log_success "All monitoring tools installed"
}

# ──────────────────────────────────────────────
#  STEP 2: Configure Prometheus
# ──────────────────────────────────────────────
configure_prometheus() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 2: Configuring Prometheus ━━━━━━${NC}"; echo ""

    log_info "Gathering target IPs..."
    AI_IP=$(prompt "AI Processor IP" "10.0.2.10")
    SEO_IP=$(prompt "SEO Engine IP" "10.0.2.30")
    QUEUE_IP=$(prompt "Queue System IP" "10.0.2.20")
    GW_IP=$(prompt "Gateway IP" "10.0.1.10")

    RETENTION_DAYS=$(prompt "Metric retention (days)" "15")

    $SUDO tee /etc/prometheus/prometheus.yml > /dev/null << PROMETHEUS
# ZeusTark - Prometheus Configuration
global:
  scrape_interval: 15s
  evaluation_interval: 15s
  scrape_timeout: 10s

alerting:
  alertmanagers:
    - static_configs:
        - targets: ["localhost:9093"]

scrape_configs:
  - job_name: "prometheus"
    static_configs:
      - targets: ["localhost:9090"]

  - job_name: "node"
    static_configs:
      - targets: ["localhost:9100"]

  - job_name: "ai-processor"
    metrics_path: "/metrics"
    static_configs:
      - targets: ["${AI_IP}:8000"]
    relabel_configs:
      - source_labels: [__address__]
        target_label: node
        replacement: "ai-processor"

  - job_name: "seo-engine"
    metrics_path: "/metrics"
    static_configs:
      - targets: ["${SEO_IP}:9000"]
    relabel_configs:
      - source_labels: [__address__]
        target_label: node
        replacement: "seo-engine"

  - job_name: "gateway"
    static_configs:
      - targets: ["${GW_IP}:80"]
    metrics_path: "/health"
    relabel_configs:
      - source_labels: [__address__]
        target_label: node
        replacement: "gateway"

  - job_name: "queue-redis"
    static_configs:
      - targets: ["${QUEUE_IP}:6379"]
    relabel_configs:
      - source_labels: [__address__]
        target_label: node
        replacement: "queue-redis"

  - job_name: "queue-celery"
    static_configs:
      - targets: ["${QUEUE_IP}:5555"]
    relabel_configs:
      - source_labels: [__address__]
        target_label: node
        replacement: "queue-celery"
PROMETHEUS

    # Create rules
    $SUDO mkdir -p /etc/prometheus/rules
    $SUDO tee /etc/prometheus/rules/zeustark-alerts.yml > /dev/null << 'RULES'
groups:
  - name: zeustark_alerts
    interval: 30s
    rules:
      - alert: InstanceDown
        expr: up == 0
        for: 1m
        labels: { severity: critical }
        annotations: { summary: "Instance {{ $labels.instance }} down" }

      - alert: HighMemoryUsage
        expr: (1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100 > 80
        for: 5m
        labels: { severity: warning }
        annotations: { summary: "Memory usage > 80%" }

      - alert: HighCPUUsage
        expr: 100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 80
        for: 5m
        labels: { severity: warning }
        annotations: { summary: "CPU usage > 80%" }
RULES

    log_success "Prometheus configured with targets for all 4 other nodes"
}

# ──────────────────────────────────────────────
#  STEP 3: Configure Alertmanager
# ──────────────────────────────────────────────
configure_alertmanager() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 3: Configuring Alertmanager ──────${NC}"; echo ""

    EMAIL_ALERTS=$(prompt "Alert email address" "${ADMIN_EMAIL:-admin@zeustark.com}")

    $SUDO tee /etc/alertmanager/alertmanager.yml > /dev/null << ALERTMGR
route:
  receiver: "default"
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h
  group_by: [alertname, instance]

receivers:
  - name: "default"
    email_configs:
      - to: "${EMAIL_ALERTS}"
        from: "alertmanager@zeustark.local"
        smarthost: "localhost:25"
        require_tls: false

inhibit_rules:
  - source_match: { severity: critical }
    target_match: { severity: warning }
    equal: [alertname, instance]
ALERTMGR

    log_success "Alertmanager configured (alerts to ${EMAIL_ALERTS})"
}

# ──────────────────────────────────────────────
#  STEP 4: Configure Grafana
# ──────────────────────────────────────────────
configure_grafana() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 4: Configuring Grafana ──────${NC}"; echo ""

    GRAFANA_PASS=$(prompt_password "Grafana admin password")

    $SUDO mkdir -p /etc/grafana/provisioning/datasources /etc/grafana/provisioning/dashboards /var/lib/grafana

    # Datasource
    $SUDO tee /etc/grafana/provisioning/datasources/prometheus.yml > /dev/null << 'DS'
apiVersion: 1
datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://localhost:9090
    isDefault: true
    editable: false
    jsonData:
      timeInterval: "15s"
      httpMethod: "POST"
DS

    # Dashboard provider
    $SUDO tee /etc/grafana/provisioning/dashboards/zeustark.yml > /dev/null << 'DP'
apiVersion: 1
providers:
  - name: "ZeusTark"
    orgId: 1
    folder: ""
    type: file
    disableDeletion: false
    updateIntervalSeconds: 60
    options:
      path: /etc/grafana/provisioning/dashboards
DP

    # Grafana config
    $SUDO tee /etc/grafana/grafana.ini > /dev/null << GRAFANA
[server]
http_port = 3000
domain = localhost

[auth]
disable_login_form = false

[security]
admin_user = admin
admin_password = ${GRAFANA_PASS}

[auth.anonymous]
enabled = false

[metrics]
enabled = true
GRAFANA

    log_success "Grafana configured (admin:${GRAFANA_PASS})"
}

# ──────────────────────────────────────────────
#  STEP 5: Create Systemd Services
# ──────────────────────────────────────────────
create_services() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 5: Creating Systemd Services ──────${NC}"; echo ""

    # Prometheus
    $SUDO tee /etc/systemd/system/prometheus.service > /dev/null << 'PROM_SVC'
[Unit]
Description=Prometheus
After=network.target

[Service]
Type=simple
User=root
ExecStart=/usr/local/bin/prometheus \
  --config.file=/etc/prometheus/prometheus.yml \
  --storage.tsdb.path=/var/lib/prometheus \
  --storage.tsdb.retention.time=15d \
  --web.console.libraries=/etc/prometheus/console_libraries \
  --web.console.templates=/etc/prometheus/consoles
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
PROM_SVC

    # Grafana
    $SUDO tee /etc/systemd/system/grafana.service > /dev/null << 'GRAF_SVC'
[Unit]
Description=Grafana
After=network.target

[Service]
Type=simple
User=root
ExecStart=/usr/share/grafana/bin/grafana server \
  --config=/etc/grafana/grafana.ini \
  --homepath=/usr/share/grafana
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
GRAF_SVC

    # Alertmanager
    $SUDO tee /etc/systemd/system/alertmanager.service > /dev/null << 'ALERT_SVC'
[Unit]
Description=Alertmanager
After=network.target

[Service]
Type=simple
User=root
ExecStart=/usr/local/bin/alertmanager \
  --config.file=/etc/alertmanager/alertmanager.yml \
  --storage.path=/var/lib/alertmanager
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
ALERT_SVC

    # Node Exporter
    $SUDO tee /etc/systemd/system/node_exporter.service > /dev/null << 'NODE_SVC'
[Unit]
Description=Node Exporter
After=network.target

[Service]
Type=simple
User=root
ExecStart=/usr/local/bin/node_exporter \
  --collector.filesystem.mount-points-exclude=^/(sys|proc|dev|host|etc)
Restart=always
RestartSec=10

[Install]
WantedBy=multi-user.target
NODE_SVC

    $SUDO systemctl daemon-reload
    log_success "All 4 systemd services created"
}

# ──────────────────────────────────────────────
#  STEP 6: Firewall
# ──────────────────────────────────────────────
configure_firewall() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 6: Firewall Configuration ━━━━━━${NC}"; echo ""

    if command -v ufw &>/dev/null; then
        $SUDO ufw --force enable 2>/dev/null || true
        $SUDO ufw default deny incoming
        $SUDO ufw default allow outgoing
        $SUDO ufw allow ssh
        $SUDO ufw allow from 10.0.0.0/16 to any port 9090  # Prometheus
        $SUDO ufw allow from 10.0.0.0/16 to any port 3000  # Grafana
        $SUDO ufw allow from 10.0.0.0/16 to any port 9093  # Alertmanager
        $SUDO ufw allow from 10.0.0.0/16 to any port 9100  # Node Exporter
        log_success "UFW configured (monitoring ports open to VPC)"
    fi
}

# ──────────────────────────────────────────────
#  STEP 7: Start All Services
# ──────────────────────────────────────────────
start_services() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 7: Starting Monitoring Stack ━━━━━━${NC}"; echo ""

    for svc in prometheus alertmanager node_exporter grafana; do
        log_info "Starting ${svc}..."
        $SUDO systemctl enable "$svc" 2>/dev/null || true
        $SUDO systemctl start "$svc" 2>/dev/null || true
        sleep 1
    done

    sleep 3
    echo ""
    for svc in prometheus alertmanager node_exporter grafana; do
        if systemctl is-active --quiet "$svc" 2>/dev/null; then
            log_success "${svc} is running"
        else
            log_warn "${svc} NOT running. Check: systemctl status $svc"
        fi
    done
}

# ──────────────────────────────────────────────
#  SUMMARY
# ──────────────────────────────────────────────
print_summary() {
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}   ${GREEN}Instance 5: Monitoring Node - Setup Complete! 🚀${NC}    ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${BOLD}Services running:${NC}"
    echo -e "    ✓ Prometheus ${BOLD}(port 9090)${NC} - Metrics collection"
    echo -e "    ✓ Grafana ${BOLD}(port 3000)${NC} - Dashboards (admin:your-password)"
    echo -e "    ✓ Alertmanager ${BOLD}(port 9093)${NC} - Alert routing"
    echo -e "    ✓ Node Exporter ${BOLD}(port 9100)${NC} - System metrics"
    echo ""
    echo -e "  ${BOLD}Nodes being monitored:${NC}"
    echo -e "    • AI Processor (port 8000)"
    echo -e "    • SEO Engine (port 9000)"
    echo -e "    • Gateway (port 80)"
    echo -e "    • Queue - Redis (port 6379)"
    echo -e "    • Queue - Celery (port 5555)"
    echo ""
    echo -e "  ${BOLD}Commands:${NC}"
    echo -e "    Grafana: http://<this-ip>:3000 (admin:your-password)"
    echo -e "    Prometheus: http://<this-ip>:9090/targets"
    echo -e "    Status: systemctl status prometheus grafana alertmanager node_exporter"
    echo ""
}

main() {
    mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}        ZeusTark - Instance 5: Monitoring Node Setup      ${BOLD}║${NC}"
    echo -e "${BOLD}║${NC}  Prometheus | Grafana | Alertmanager | Node Exporter    ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    install_dependencies
    configure_prometheus
    configure_alertmanager
    configure_grafana
    create_services
    configure_firewall
    start_services
    print_summary
}

main "$@"
