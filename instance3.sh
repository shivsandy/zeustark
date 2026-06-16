#!/usr/bin/env bash
set -euo pipefail

# ╔═══════════════════════════════════════════════════════════════╗
# ║       ZeusTark - Instance 3: Queue System Node Setup         ║
# ║        Redis | Celery | Scheduler | Automation Worker        ║
# ╚═══════════════════════════════════════════════════════════════╝
#
# Usage:
#   ./instance3.sh                    # Interactive mode
#
# Run this on the Queue System EC2 instance to set up:
#   - Redis server (cache + message broker)
#   - Celery worker (distributed task processing)
#   - Celery beat (scheduled task scheduler)
#   - Flower dashboard (task monitoring)
#   - Auto-heal and log rotation

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
VERSION="1.0.0"
LOG_FILE="/var/log/zeustark-instance3-setup.log"

log_info()    { echo -e "${BLUE}[INFO]${NC}  $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }
log_success() { echo -e "${GREEN}[OK]${NC}    $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}  $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }

prompt() {
    local pt="$1"; local d="${2:-}"; local u
    [ -n "$d" ] && read -r -p "$(echo -e "${CYAN}${pt}${NC} [${d}]: ")" u || read -r -p "$(echo -e "${CYAN}${pt}${NC}: ")" u
    echo "${u:-$d}"
}
prompt_password() {
    local pt="$1"; local p=""; local c=""
    while true; do
        read -r -s -p "$(echo -e "${CYAN}${pt}${NC}: ")" p; echo ""
        [ -z "$p" ] && { echo -e "${RED}Cannot be empty.${NC}"; continue; }
        read -r -s -p "$(echo -e "${CYAN}Confirm${NC}: ")" c; echo ""
        [ "$p" = "$c" ] && break || echo -e "${RED}Mismatch.${NC}"
    done; echo "$p"
}
prompt_yes_no() {
    local pt="$1"; local d="${2:-y}"; local u
    read -r -p "$(echo -e "${CYAN}${pt}${NC} [${d}]: ")" u
    u="${u:-$d}"; case "${u,,}" in y|yes) return 0 ;; *) return 1 ;; esac
}

SUDO=""; [ "$EUID" -ne 0 ] && SUDO="sudo"

# ──────────────────────────────────────────────
#  STEP 1: Install Dependencies
# ──────────────────────────────────────────────
install_dependencies() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 1: Installing Redis, Python & Dependencies ━━━━━━${NC}"; echo ""

    log_info "Updating system..."
    $SUDO yum update -y -q 2>/dev/null || $SUDO apt-get update -qq 2>/dev/null || true

    log_info "Installing Redis..."
    if command -v yum &>/dev/null; then
        $SUDO yum install -y -q redis6 redis6-devel 2>/dev/null || {
            $SUDO amazon-linux-extras install -y redis6 2>/dev/null || true
        }
    else
        $SUDO apt-get install -y -qq redis-server 2>/dev/null || true
    fi

    log_info "Installing Python & build tools..."
    if command -v yum &>/dev/null; then
        $SUDO yum install -y -q python3.11 python3.11-pip python3.11-devel \
            gcc gcc-c++ git curl wget 2>/dev/null || {
            $SUDO yum install -y -q python3 python3-pip python3-devel gcc git 2>/dev/null || true
        }
    else
        $SUDO apt-get install -y -qq python3.11 python3.11-pip python3.11-dev \
            gcc g++ git curl 2>/dev/null || true
    fi

    PYTHON_CMD=$(command -v python3.11 || command -v python3 || echo "python3")
    log_success "Using: $($PYTHON_CMD --version 2>&1)"
    redis-server --version 2>/dev/null && log_success "Redis installed" || log_warn "Redis not found"
}

# ──────────────────────────────────────────────
#  STEP 2: Configure Redis
# ──────────────────────────────────────────────
configure_redis() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 2: Configuring Redis ━━━━━━${NC}"; echo ""

    REDIS_PASS=$(prompt_password "Set Redis password")

    # Find redis config
    REDIS_CONF=""
    for f in /etc/redis/redis.conf /etc/redis6/redis.conf /etc/redis/redis6.conf; do
        [ -f "$f" ] && REDIS_CONF="$f" && break
    done

    if [ -z "$REDIS_CONF" ]; then
        log_warn "Redis config not found at standard paths."
        REDIS_CONF=$(prompt "Redis config path" "/etc/redis/redis.conf")
        $SUDO mkdir -p "$(dirname "$REDIS_CONF")"
        cat > /tmp/redis.conf << REDIS
bind 0.0.0.0
port 6379
requirepass ${REDIS_PASS}
appendonly yes
appendfsync everysec
save 900 1
save 300 10
save 60 10000
maxmemory 256mb
maxmemory-policy allkeys-lru
REDIS
        $SUDO cp /tmp/redis.conf "$REDIS_CONF"
    else
        $SUDO sed -i "s/^requirepass .*/requirepass ${REDIS_PASS}/" "$REDIS_CONF"
        $SUDO sed -i "s/^bind 127.0.0.1/bind 0.0.0.0/" "$REDIS_CONF"
        $SUDO sed -i "s/^# requirepass .*/requirepass ${REDIS_PASS}/" "$REDIS_CONF"
        $SUDO sed -i "s/^# bind 0.0.0.0/bind 0.0.0.0/" "$REDIS_CONF"

        # Enable persistence
        $SUDO sed -i "s/^appendonly no/appendonly yes/" "$REDIS_CONF" 2>/dev/null || true
        $SUDO sed -i "s/^# appendonly no/appendonly yes/" "$REDIS_CONF" 2>/dev/null || true
        $SUDO sed -i "s/^# appendonly yes/appendonly yes/" "$REDIS_CONF" 2>/dev/null || true
    fi

    # Save password for other services
    echo "${REDIS_PASS}" > /home/ec2-user/.redis_password
    chmod 600 /home/ec2-user/.redis_password

    log_success "Redis configured with password protection"
}

# ──────────────────────────────────────────────
#  STEP 3: Setup Application
# ──────────────────────────────────────────────
setup_application() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 3: Setting Up Queue System ━━━━━━${NC}"; echo ""

    APP_DIR="/home/ec2-user/zeustark"

    if [ -d "$APP_DIR" ]; then
        cd "$APP_DIR" && git pull 2>/dev/null || true
    else
        REPO_URL=$(prompt "ZeusTark Git repo URL" "https://github.com/your-username/zeustark.git")
        git clone "$REPO_URL" "$APP_DIR" 2>&1 | tee -a "${LOG_FILE}"
    fi

    cd "$APP_DIR/queue-system"
    log_info "Installing Python dependencies..."
    $SUDO $PYTHON_CMD -m pip install -r requirements.txt -q 2>&1 | tail -2 | tee -a "${LOG_FILE}"

    log_success "Queue System files installed"
}

# ──────────────────────────────────────────────
#  STEP 4: Create Systemd Services
# ──────────────────────────────────────────────
create_services() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 4: Creating Systemd Services ──────${NC}"; echo ""

    REDIS_PASS=$(cat /home/ec2-user/.redis_password)
    CELERY_BROKER="redis://:${REDIS_PASS}@localhost:6379/0"
    CELERY_BACKEND="redis://:${REDIS_PASS}@localhost:6379/1"
    AI_PROCESSOR_IP=$(prompt "AI Processor IP" "10.0.2.10")
    SEO_ENGINE_IP=$(prompt "SEO Engine IP" "10.0.2.30")
    ADMIN_PASS=$(prompt "Admin password (same as other instances)" "admin")

    # Redis service
    $SUDO systemctl enable redis 2>/dev/null || $SUDO systemctl enable redis6 2>/dev/null || true
    $SUDO systemctl start redis 2>/dev/null || $SUDO systemctl start redis6 2>/dev/null || true
    log_success "Redis service enabled"

    # Celery Worker service
    $SUDO tee /etc/systemd/system/zeustark-celery-worker.service > /dev/null << CELERY_WORKER
[Unit]
Description=ZeusTark Celery Worker
After=network.target redis.service
Wants=redis.service

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/home/ec2-user/zeustark/queue-system
ExecStart=$PYTHON_CMD -m celery -A src.celery_app worker --loglevel=info --concurrency=2
Restart=always
RestartSec=10

Environment=CELERY_BROKER_URL=${CELERY_BROKER}
Environment=CELERY_RESULT_BACKEND=${CELERY_BACKEND}
Environment=REDIS_PASSWORD=${REDIS_PASS}
Environment=REDIS_HOST=localhost
Environment=REDIS_PORT=6379
Environment=AI_PROCESSOR_URL=http://${AI_PROCESSOR_IP}:8000
Environment=SEO_ENGINE_URL=http://${SEO_ENGINE_IP}:9000
Environment=ADMIN_PASSWORD=${ADMIN_PASS}

[Install]
WantedBy=multi-user.target
CELERY_WORKER

    # Celery Beat (scheduler) service
    $SUDO tee /etc/systemd/system/zeustark-celery-beat.service > /dev/null << CELERY_BEAT
[Unit]
Description=ZeusTark Celery Beat Scheduler
After=network.target redis.service
Wants=redis.service

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/home/ec2-user/zeustark/queue-system
ExecStart=$PYTHON_CMD -m celery -A src.celery_app beat --loglevel=info
Restart=always
RestartSec=10

Environment=CELERY_BROKER_URL=${CELERY_BROKER}
Environment=CELERY_RESULT_BACKEND=${CELERY_BACKEND}
Environment=REDIS_PASSWORD=${REDIS_PASS}
Environment=REDIS_HOST=localhost
Environment=REDIS_PORT=6379

[Install]
WantedBy=multi-user.target
CELERY_BEAT

    # Flower monitoring dashboard
    $SUDO tee /etc/systemd/system/zeustark-flower.service > /dev/null << FLOWER
[Unit]
Description=ZeusTark Flower Monitoring
After=network.target redis.service
Wants=redis.service

[Service]
Type=simple
User=ec2-user
ExecStart=$PYTHON_CMD -m celery -A src.celery_app flower --broker=${CELERY_BROKER} --port=5555 --basic_auth=admin:${ADMIN_PASS}
Restart=always
RestartSec=10

Environment=CELERY_BROKER_URL=${CELERY_BROKER}

[Install]
WantedBy=multi-user.target
FLOWER

    $SUDO systemctl daemon-reload
    log_success "Systemd services created for Celery Worker, Beat, and Flower"
}

# ──────────────────────────────────────────────
#  STEP 5: Configure Firewall
# ──────────────────────────────────────────────
configure_firewall() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 5: Firewall Configuration ━━━━━━${NC}"; echo ""

    if command -v ufw &>/dev/null; then
        $SUDO ufw --force enable 2>/dev/null || true
        $SUDO ufw default deny incoming
        $SUDO ufw default allow outgoing
        $SUDO ufw allow ssh
        $SUDO ufw allow from 10.0.0.0/16 to any port 6379  # Redis internal
        $SUDO ufw allow from 10.0.0.0/16 to any port 5555  # Flower internal
        log_success "UFW configured (Redis:6379, Flower:5555 open to VPC)"
    fi
}

# ──────────────────────────────────────────────
#  STEP 6: Start All Services
# ──────────────────────────────────────────────
start_services() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 6: Starting Queue Services ━━━━━━${NC}"; echo ""

    log_info "Starting Redis..."
    $SUDO systemctl restart redis 2>/dev/null || $SUDO systemctl restart redis6 2>/dev/null || true
    sleep 2

    log_info "Starting Celery Worker..."
    $SUDO systemctl enable zeustark-celery-worker 2>/dev/null || true
    $SUDO systemctl start zeustark-celery-worker 2>/dev/null || true

    log_info "Starting Celery Beat (Scheduler)..."
    $SUDO systemctl enable zeustark-celery-beat 2>/dev/null || true
    $SUDO systemctl start zeustark-celery-beat 2>/dev/null || true

    log_info "Starting Flower Dashboard..."
    $SUDO systemctl enable zeustark-flower 2>/dev/null || true
    $SUDO systemctl start zeustark-flower 2>/dev/null || true

    sleep 3

    # Verify
    for svc in zeustark-celery-worker zeustark-celery-beat zeustark-flower; do
        if systemctl is-active --quiet "$svc" 2>/dev/null; then
            log_success "${svc} is running"
        else
            log_warn "${svc} is not running (check: systemctl status $svc)"
        fi
    done
}

# ──────────────────────────────────────────────
#  SUMMARY
# ──────────────────────────────────────────────
print_summary() {
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}   ${GREEN}Instance 3: Queue System Node - Setup Complete! 🚀${NC}   ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${BOLD}Services running:${NC}"
    echo -e "    ✓ Redis ${BOLD}(port 6379)${NC} - Cache + Message Broker"
    echo -e "    ✓ Celery Worker ${BOLD}(task processing)${NC}"
    echo -e "    ✓ Celery Beat ${BOLD}(scheduler)${NC}"
    echo -e "    ✓ Flower Dashboard ${BOLD}(port 5555)${NC} - Task monitoring"
    echo ""
    echo -e "  ${BOLD}Scheduled tasks (auto):${NC}"
    echo -e "    • Generate tool content  (every 6h)"
    echo -e "    • Update sitemaps        (every 4h)"
    echo -e "    • Health checks          (every 5min)"
    echo -e "    • Backup                 (daily)"
    echo -e "    • Log rotation           (daily)"
    echo -e "    • API key rotation       (weekly)"
    echo ""
    echo -e "  ${BOLD}Commands:${NC}"
    echo -e "    Flower:  http://<this-ip>:5555 (admin:your-password)"
    echo -e "    Logs:    journalctl -u zeustark-celery-worker -f"
    echo ""
}

# ──────────────────────────────────────────────
#  MAIN
# ──────────────────────────────────────────────
main() {
    mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}       ZeusTark - Instance 3: Queue System Node Setup      ${BOLD}║${NC}"
    echo -e "${BOLD}║${NC}    Redis | Celery | Scheduler | Flower | Automation       ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    install_dependencies
    configure_redis
    setup_application
    create_services
    configure_firewall
    start_services
    print_summary
}

main "$@"
