#!/usr/bin/env bash
set -euo pipefail

# ╔═══════════════════════════════════════════════════════════════╗
# ║        ZeusTark - Instance 2: AI Processor Node Setup        ║
# ║    Python | FastAPI | OpenRouter | Tool Generation | LLM     ║
# ╚═══════════════════════════════════════════════════════════════╝
#
# Usage:
#   ./instance2.sh                    # Interactive mode
#
# Run this on the AI Processor EC2 instance to set up:
#   - Python 3.11 + FastAPI server
#   - OpenRouter API manager with 8-key rotation
#   - AI Tool Generator (100+ tools)
#   - API endpoints for all tool services
#   - Redis client for caching

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
VERSION="1.0.0"
LOG_FILE="/var/log/zeustark-instance2-setup.log"

log_info()    { echo -e "${BLUE}[INFO]${NC}  $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }
log_success() { echo -e "${GREEN}[OK]${NC}    $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}  $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $(date '+%H:%M:%S') $*" | tee -a "${LOG_FILE}"; }

prompt() {
    local prompt_text="$1"; local default_value="${2:-}"; local user_input
    if [ -n "$default_value" ]; then
        read -r -p "$(echo -e "${CYAN}${prompt_text}${NC} [${default_value}]: ")" user_input
        echo "${user_input:-$default_value}"
    else
        read -r -p "$(echo -e "${CYAN}${prompt_text}${NC}: ")" user_input
        echo "${user_input}"
    fi
}

prompt_password() {
    local prompt_text="$1"; local password=""; local confirm=""
    while true; do
        read -r -s -p "$(echo -e "${CYAN}${prompt_text}${NC}: ")" password; echo ""
        [ -z "$password" ] && { echo -e "${RED}Cannot be empty.${NC}"; continue; }
        read -r -s -p "$(echo -e "${CYAN}Confirm${NC}: ")" confirm; echo ""
        [ "$password" = "$confirm" ] && break || echo -e "${RED}Mismatch.${NC}"
    done; echo "$password"
}

prompt_yes_no() {
    local prompt_text="$1"; local default="${2:-y}"; local user_input
    read -r -p "$(echo -e "${CYAN}${prompt_text}${NC} [${default}]: ")" user_input
    user_input="${user_input:-$default}"; case "${user_input,,}" in y|yes) return 0 ;; *) return 1 ;; esac
}

SUDO=""
[ "$EUID" -ne 0 ] && SUDO="sudo"

# ──────────────────────────────────────────────
#  STEP 1: Install Dependencies
# ──────────────────────────────────────────────
install_dependencies() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 1: Installing Python & Dependencies ━━━━━━${NC}"; echo ""

    log_info "Updating system..."
    $SUDO yum update -y -q 2>/dev/null || $SUDO apt-get update -qq 2>/dev/null || true

    log_info "Installing Python 3.11 and build tools..."
    if command -v yum &>/dev/null; then
        $SUDO yum install -y -q python3.11 python3.11-pip python3.11-devel \
            gcc gcc-c++ make git curl wget redis6 2>/dev/null || {
            # Amazon Linux fallback
            $SUDO yum install -y -q python3 python3-pip python3-devel \
                gcc gcc-c++ make git curl wget 2>/dev/null || true
        }
    else
        $SUDO apt-get install -y -qq python3.11 python3.11-pip python3.11-dev \
            gcc g++ make git curl wget redis-server 2>/dev/null || true
    fi

    PYTHON_CMD=$(command -v python3.11 || command -v python3 || echo "python3")
    log_success "Using: $($PYTHON_CMD --version 2>&1)"
}

# ──────────────────────────────────────────────
#  STEP 2: Configure OpenRouter API Keys
# ──────────────────────────────────────────────
configure_openrouter() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 2: OpenRouter API Keys ━━━━━━${NC}"; echo ""
    echo -e "${YELLOW}Get keys at: https://openrouter.ai/keys${NC}"

    NUM_KEYS=$(prompt "How many OpenRouter API keys? (2-8)" "2")
    [[ "$NUM_KEYS" =~ ^[2-8]$ ]] || { log_warn "Invalid. Using 2."; NUM_KEYS=2; }

    declare -a KEYS
    for i in $(seq 1 "$NUM_KEYS"); do
        local key=""
        while [ -z "$key" ]; do
            key=$(prompt "OpenRouter API Key #${i}" "")
            [ -z "$key" ] && echo -e "${RED}Required.${NC}"
        done
        KEYS[$i]="$key"
    done

    AI_MODEL=$(prompt "Primary model" "google/gemini-2.0-flash-free:free")
    FALLBACK_MODEL=$(prompt "Fallback model" "meta-llama/llama-3.2-3b-instruct:free")
    ADMIN_PASS=$(prompt_password "Admin password for API access")

    # Save keys
    cat > /home/ec2-user/.openrouter.env << OPENROUTER
OPENROUTER_BASE_URL=https://openrouter.ai/api/v1
OPENROUTER_MODEL=${AI_MODEL}
OPENROUTER_FALLBACK_MODEL=${FALLBACK_MODEL}
OPENROUTER_TIMEOUT_SECONDS=30
OPENROUTER_MAX_RETRIES=3
KEY_ROTATION_INTERVAL_HOURS=24
HEALTH_CHECK_INTERVAL_MINUTES=5
ADMIN_PASSWORD=${ADMIN_PASS}
DOMAIN=${DOMAIN:-localhost}
OPENROUTER

    for i in $(seq 1 "$NUM_KEYS"); do
        echo "OPENROUTER_API_KEY_${i}=${KEYS[$i]}" >> /home/ec2-user/.openrouter.env
    done

    log_success "${NUM_KEYS} OpenRouter keys configured"
}

# ──────────────────────────────────────────────
#  STEP 3: Clone & Setup Application
# ──────────────────────────────────────────────
setup_application() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 3: Setting Up Application ━━━━━━${NC}"; echo ""

    REPO_URL=$(prompt "ZeusTark Git repo URL" "https://github.com/your-username/zeustark.git")
    APP_DIR="/home/ec2-user/zeustark"

    if [ -d "$APP_DIR" ]; then
        log_info "Updating existing installation..."
        cd "$APP_DIR" && git pull 2>/dev/null || true
    else
        log_info "Cloning repository..."
        git clone "$REPO_URL" "$APP_DIR" 2>&1 | tee -a "${LOG_FILE}"
    fi

    cd "$APP_DIR"

    log_info "Installing Python dependencies..."
    $SUDO $PYTHON_CMD -m pip install --upgrade pip -q 2>/dev/null || true
    $SUDO $PYTHON_CMD -m pip install -r ai-processor/requirements.txt -q 2>&1 | tail -3 | tee -a "${LOG_FILE}"

    log_success "Application files set up at ${APP_DIR}"
}

# ──────────────────────────────────────────────
#  STEP 4: Create Systemd Service
# ──────────────────────────────────────────────
create_service() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 4: Creating Systemd Service ──────${NC}"; echo ""

    REDIS_HOST=$(prompt "Redis / Queue System IP" "10.0.2.20")
    REDIS_PORT=$(prompt "Redis port" "6379")
    REDIS_PASS=$(prompt_password "Redis password")

    $SUDO tee /etc/systemd/system/zeustark-ai-processor.service > /dev/null << SERVICE
[Unit]
Description=ZeusTark AI Processor Node
After=network.target
Wants=network-online.target

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/home/ec2-user/zeustark/ai-processor
ExecStart=$PYTHON_CMD -m uvicorn src.main:app --host 0.0.0.0 --port 8000 --workers 2 --log-level info
Restart=always
RestartSec=10
StartLimitBurst=3

EnvironmentFile=/home/ec2-user/.openrouter.env
Environment=REDIS_HOST=${REDIS_HOST}
Environment=REDIS_PORT=${REDIS_PORT}
Environment=REDIS_PASSWORD=${REDIS_PASS}
Environment=PYTHONPATH=/home/ec2-user/zeustark/ai-processor

[Install]
WantedBy=multi-user.target
SERVICE

    $SUDO tee /etc/systemd/system/zeustark-health-check.service > /dev/null << HEALTH
[Unit]
Description=ZeusTark Periodic Health Check
[Service]
Type=oneshot
ExecStart=/bin/bash -c 'curl -sf http://localhost:8000/health || systemctl restart zeustark-ai-processor'
HEALTH

    $SUDO tee /etc/systemd/system/zeustark-health-check.timer > /dev/null << TIMER
[Unit]
Description=Run health check every 5 minutes
[Timer]
OnBootSec=5min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target
TIMER

    $SUDO systemctl daemon-reload
    log_success "Systemd services created"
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
        $SUDO ufw allow from 10.0.0.0/16 to any port 8000  # Internal API
        log_success "UFW configured (port 8000 open to VPC only)"
    fi
}

# ──────────────────────────────────────────────
#  STEP 6: Start Services
# ──────────────────────────────────────────────
start_services() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 6: Starting AI Processor ━━━━━━${NC}"; echo ""

    $SUDO systemctl enable zeustark-ai-processor 2>/dev/null || true
    $SUDO systemctl enable zeustark-health-check.timer 2>/dev/null || true
    $SUDO systemctl start zeustark-ai-processor 2>/dev/null || true
    $SUDO systemctl start zeustark-health-check.timer 2>/dev/null || true

    sleep 3
    if curl -sf http://localhost:8000/health > /dev/null 2>&1; then
        log_success "AI Processor is running on port 8000"
    else
        log_warn "Service may still be starting. Check: systemctl status zeustark-ai-processor"
    fi

    log_success "Auto-heal timer active (every 5 minutes)"
}

# ──────────────────────────────────────────────
#  SUMMARY
# ──────────────────────────────────────────────
print_summary() {
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}    ${GREEN}Instance 2: AI Processor Node - Setup Complete! 🚀${NC}    ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${BOLD}Services:${NC}"
    echo -e "    ✓ FastAPI server on ${BOLD}port 8000${NC}"
    echo -e "    ✓ OpenRouter with ${NUM_KEYS} API keys (rotation + failover)"
    echo -e "    ✓ Auto-heal timer (every 5 min)"
    echo ""
    echo -e "  ${BOLD}Files:${NC}"
    echo -e "    App:  /home/ec2-user/zeustark/ai-processor/"
    echo -e "    Env:  /home/ec2-user/.openrouter.env"
    echo ""
    echo -e "  ${BOLD}Commands:${NC}"
    echo -e "    Status:  systemctl status zeustark-ai-processor"
    echo -e "    Logs:    journalctl -u zeustark-ai-processor -f"
    echo -e "    Test:    curl http://localhost:8000/health"
    echo -e "    Test:    curl http://localhost:8000/api/v1/tools"
    echo ""
}

# ──────────────────────────────────────────────
#  MAIN
# ──────────────────────────────────────────────
main() {
    mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}      ZeusTark - Instance 2: AI Processor Node Setup      ${BOLD}║${NC}"
    echo -e "${BOLD}║${NC}    Python | FastAPI | OpenRouter | 100+ AI Tools         ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    install_dependencies
    configure_openrouter
    setup_application
    create_service
    configure_firewall
    start_services
    print_summary
}

main "$@"
