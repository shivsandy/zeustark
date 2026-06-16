#!/usr/bin/env bash
set -euo pipefail

# ╔═══════════════════════════════════════════════════════════════╗
# ║        ZeusTark - Instance 4: SEO Engine Node Setup          ║
# ║    Page Generator | Sitemaps | Structured Data | Linking     ║
# ╚═══════════════════════════════════════════════════════════════╝
#
# Usage:
#   ./instance4.sh                    # Interactive mode
#
# Run this on the SEO Engine EC2 instance to set up:
#   - Python + FastAPI for page serving
#   - HTML page generator (100+ tool pages)
#   - XML sitemap generator
#   - JSON-LD structured data generator
#   - Internal linking engine
#   - Jinja2 template rendering

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
VERSION="1.0.0"
LOG_FILE="/var/log/zeustark-instance4-setup.log"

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

SUDO=""; [ "$EUID" -ne 0 ] && SUDO="sudo"

# ──────────────────────────────────────────────
#  STEP 1: Install Dependencies
# ──────────────────────────────────────────────
install_dependencies() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 1: Installing Python & Dependencies ━━━━━━${NC}"; echo ""

    log_info "Updating system packages..."
    $SUDO yum update -y -q 2>/dev/null || $SUDO apt-get update -qq 2>/dev/null || true

    log_info "Installing Python 3.11, Nginx, and tools..."
    if command -v yum &>/dev/null; then
        $SUDO yum install -y -q python3.11 python3.11-pip python3.11-devel \
            nginx gcc gcc-c++ git curl wget 2>/dev/null || {
            $SUDO yum install -y -q python3 python3-pip python3-devel nginx git 2>/dev/null || true
        }
    else
        $SUDO apt-get install -y -qq python3.11 python3.11-pip python3.11-dev \
            nginx gcc g++ git curl 2>/dev/null || true
    fi

    PYTHON_CMD=$(command -v python3.11 || command -v python3 || echo "python3")
    $SUDO $PYTHON_CMD -m pip install --upgrade pip -q 2>/dev/null || true
    log_success "Using: $($PYTHON_CMD --version 2>&1)"

    # Create directories for generated pages
    $SUDO mkdir -p /var/www/zeustark/tools /var/www/zeustark/categories /var/www/zeustark/structured-data
    $SUDO chown -R ec2-user:ec2-user /var/www/zeustark
    log_success "Directories created at /var/www/zeustark/"
}

# ──────────────────────────────────────────────
#  STEP 2: Configure Domain & Settings
# ──────────────────────────────────────────────
configure_settings() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 2: Domain & SEO Settings ━━━━━━${NC}"; echo ""

    DOMAIN=$(prompt "Domain name" "${DOMAIN:-}")
    ADMIN_PASS=$(prompt_password "Admin password for API access")
    REDIS_HOST=$(prompt "Redis / Queue System IP" "10.0.2.20")
    REDIS_PORT=$(prompt "Redis port" "6379")
    REDIS_PASS=$(prompt_password "Redis password")
    AMAZON_TAG=$(prompt "Amazon affiliate tag (optional)" "")
    SHAREASALE_ID=$(prompt "ShareASale ID (optional)" "")

    # Write env file
    cat > /home/ec2-user/.seo-engine.env << SEOENV
DOMAIN=${DOMAIN}
ADMIN_PASSWORD=${ADMIN_PASS}
REDIS_HOST=${REDIS_HOST}
REDIS_PORT=${REDIS_PORT}
REDIS_PASSWORD=${REDIS_PASS}
CACHE_TTL_SECONDS=3600
GENERATED_PAGES_DIR=/var/www/zeustark
AMAZON_AFFILIATE_ID=${AMAZON_TAG}
SHAREASALE_ID=${SHAREASALE_ID}
LOG_LEVEL=INFO
SEOENV

    chmod 600 /home/ec2-user/.seo-engine.env
    log_success "SEO Engine settings saved"
}

# ──────────────────────────────────────────────
#  STEP 3: Clone App & Install Deps
# ──────────────────────────────────────────────
setup_application() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 3: Installing Application ━━━━━━${NC}"; echo ""

    APP_DIR="/home/ec2-user/zeustark"

    if [ -d "$APP_DIR" ]; then
        cd "$APP_DIR" && git pull 2>/dev/null || true
    else
        REPO_URL=$(prompt "ZeusTark Git repo URL" "https://github.com/your-username/zeustark.git")
        git clone "$REPO_URL" "$APP_DIR" 2>&1 | tee -a "${LOG_FILE}"
    fi

    cd "$APP_DIR/seo-engine"
    log_info "Installing Python packages..."
    $SUDO $PYTHON_CMD -m pip install -r requirements.txt -q 2>&1 | tail -2 | tee -a "${LOG_FILE}"

    log_success "Application files installed at $APP_DIR/seo-engine/"
}

# ──────────────────────────────────────────────
#  STEP 4: Create Systemd Service
# ──────────────────────────────────────────────
create_service() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 4: Creating Systemd Service ──────${NC}"; echo ""

    $SUDO tee /etc/systemd/system/zeustark-seo-engine.service > /dev/null << SERVICE
[Unit]
Description=ZeusTark SEO Engine
After=network.target
Wants=network-online.target

[Service]
Type=simple
User=ec2-user
WorkingDirectory=/home/ec2-user/zeustark/seo-engine
ExecStart=$PYTHON_CMD -m uvicorn src.main:app --host 0.0.0.0 --port 9000 --workers 2 --log-level info
Restart=always
RestartSec=10

EnvironmentFile=/home/ec2-user/.seo-engine.env
Environment=PYTHONPATH=/home/ec2-user/zeustark/seo-engine

[Install]
WantedBy=multi-user.target
SERVICE

    # Auto-heal timer
    $SUDO tee /etc/systemd/system/zeustark-seo-health.timer > /dev/null << TIMER
[Unit]
Description=SEO Engine health check every 5 min
[Timer]
OnBootSec=5min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target
TIMER

    $SUDO tee /etc/systemd/system/zeustark-seo-health.service > /dev/null << HEALTH
[Unit]
Description=ZeusTark SEO Health Check
[Service]
Type=oneshot
ExecStart=/bin/bash -c 'curl -sf http://localhost:9000/health || systemctl restart zeustark-seo-engine'
HEALTH

    $SUDO systemctl daemon-reload
    log_success "Systemd services created"
}

# ──────────────────────────────────────────────
#  STEP 5: Configure Nginx for Page Serving
# ──────────────────────────────────────────────
configure_nginx() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 5: Configuring Nginx ──────${NC}"; echo ""

    $SUDO tee /etc/nginx/conf.d/zeustark-seo.conf > /dev/null << NGINX
server {
    listen 8080;
    server_name _;

    root /var/www/zeustark;
    index index.html;

    # Tool pages
    location /tools/ {
        try_files \$uri \$uri/ /tools/index.html;
        expires 1h;
        add_header Cache-Control "public";
    }

    # Category pages
    location /categories/ {
        try_files \$uri \$uri/ /categories/index.html;
        expires 1h;
        add_header Cache-Control "public";
    }

    # Sitemap
    location /sitemap.xml {
        alias /var/www/zeustark/sitemap.xml;
        expires 1h;
    }

    # SEO Engine API proxy
    location /api/ {
        proxy_pass http://127.0.0.1:9000;
        proxy_set_header Host \$host;
        proxy_set_header X-Real-IP \$remote_addr;
    }

    # Health
    location /health {
        proxy_pass http://127.0.0.1:9000/health;
        access_log off;
    }
}
NGINX

    $SUDO nginx -t 2>/dev/null && {
        $SUDO systemctl enable nginx 2>/dev/null || true
        $SUDO systemctl restart nginx 2>/dev/null || true
        log_success "Nginx configured on port 8080"
    } || log_warn "Nginx config has errors, check /etc/nginx/conf.d/zeustark-seo.conf"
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
        $SUDO ufw allow from 10.0.0.0/16 to any port 9000
        $SUDO ufw allow from 10.0.0.0/16 to any port 8080
        log_success "UFW configured (ports 9000, 8080 open to VPC)"
    fi
}

# ──────────────────────────────────────────────
#  STEP 7: Start Service
# ──────────────────────────────────────────────
start_services() {
    echo ""; echo -e "${BOLD}━━━━━━ Step 7: Starting SEO Engine ━━━━━━${NC}"; echo ""

    $SUDO systemctl enable zeustark-seo-engine 2>/dev/null || true
    $SUDO systemctl enable zeustark-seo-health.timer 2>/dev/null || true
    $SUDO systemctl start zeustark-seo-engine 2>/dev/null || true
    $SUDO systemctl start zeustark-seo-health.timer 2>/dev/null || true

    sleep 3
    curl -sf http://localhost:9000/health > /dev/null 2>&1 && \
        log_success "SEO Engine is running on port 9000" || \
        log_warn "Service may still be starting"
}

# ──────────────────────────────────────────────
#  SUMMARY
# ──────────────────────────────────────────────
print_summary() {
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}   ${GREEN}Instance 4: SEO Engine Node - Setup Complete! 🚀${NC}   ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${BOLD}Services running:${NC}"
    echo -e "    ✓ FastAPI Server ${BOLD}(port 9000)${NC} - SEO API"
    echo -e "    ✓ Nginx ${BOLD}(port 8080)${NC} - Static page serving"
    echo -e "    ✓ Auto-heal timer (every 5 min)"
    echo ""
    echo -e "  ${BOLD}Generated pages stored at: /var/www/zeustark/${NC}"
    echo "    tools/       - Individual tool pages"
    echo "    categories/  - Category landing pages"
    echo "    sitemap.xml  - XML sitemap"
    echo ""
    echo -e "  ${BOLD}Commands:${NC}"
    echo -e "    Status: systemctl status zeustark-seo-engine"
    echo -e "    Logs:   journalctl -u zeustark-seo-engine -f"
    echo -e "    Test:   curl http://localhost:9000/health"
    echo ""
}

main() {
    mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}       ZeusTark - Instance 4: SEO Engine Node Setup       ${BOLD}║${NC}"
    echo -e "${BOLD}║${NC}   Pages | Sitemaps | Structured Data | Internal Links    ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    install_dependencies
    configure_settings
    setup_application
    create_service
    configure_nginx
    configure_firewall
    start_services
    print_summary
}

main "$@"
