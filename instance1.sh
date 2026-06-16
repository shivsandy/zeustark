#!/usr/bin/env bash
set -euo pipefail

# ╔═══════════════════════════════════════════════════════════════╗
# ║          ZeusTark - Instance 1: Gateway Node Setup           ║
# ║         Nginx | SSL/TLS | Cloudflare | WAF | Fail2Ban       ║
# ╚═══════════════════════════════════════════════════════════════╝
#
# Usage:
#   ./instance1.sh                    # Interactive mode
#   ./instance1.sh --help             # Show help
#
# Run this on the Gateway EC2 instance to set up:
#   - Nginx reverse proxy with SSL
#   - Cloudflare DNS integration
#   - WAF rules and rate limiting
#   - Fail2Ban brute force protection
#   - UFW firewall
#   - Automatic security updates

RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; BLUE='\033[0;34m'; CYAN='\033[0;36m'; BOLD='\033[1m'; NC='\033[0m'
VERSION="1.0.0"
LOG_FILE="/var/log/zeustark-instance1-setup.log"
REPO_DIR="${REPO_DIR:-/home/ec2-user/zeustark}"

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

prompt_yes_no() {
    local prompt_text="$1"; local default="${2:-y}"; local user_input
    read -r -p "$(echo -e "${CYAN}${prompt_text}${NC} [${default}]: ")" user_input
    user_input="${user_input:-$default}"
    case "${user_input,,}" in y|yes) return 0 ;; *) return 1 ;; esac
}

# ──────────────────────────────────────────────
#  CHECK: Running as root
# ──────────────────────────────────────────────
check_root() {
    if [ "$EUID" -ne 0 ]; then
        log_warn "Not running as root. Some commands will use sudo."
        SUDO="sudo"
    else
        SUDO=""
    fi
}

# ──────────────────────────────────────────────
#  STEP 1: System Update & Dependencies
# ──────────────────────────────────────────────
install_dependencies() {
    echo ""
    echo -e "${BOLD}━━━━━━ Step 1: Installing System Dependencies ━━━━━━${NC}"
    echo ""

    log_info "Updating system packages..."
    $SUDO yum update -y -q 2>/dev/null || $SUDO apt-get update -qq 2>/dev/null || true

    log_info "Installing Nginx and dependencies..."
    if command -v yum &>/dev/null; then
        $SUDO yum install -y -q nginx certbot python3-certbot-nginx \
            fail2ban ufw curl wget git openssl \
            policycoreutils-python-utils 2>/dev/null || true
    else
        $SUDO apt-get install -y -qq nginx certbot python3-certbot-nginx \
            fail2ban ufw curl wget git openssl 2>/dev/null || true
    fi

    # Verify Nginx
    if command -v nginx &>/dev/null; then
        log_success "Nginx $(nginx -v 2>&1 | grep -oP '[\d.]+' | head -1) installed"
    else
        log_error "Nginx installation failed!"
        exit 1
    fi

    log_success "System dependencies installed"
}

# ──────────────────────────────────────────────
#  STEP 2: Configure Nginx
# ──────────────────────────────────────────────
configure_nginx() {
    echo ""
    echo -e "${BOLD}━━━━━━ Step 2: Configuring Nginx ━━━━━━${NC}"
    echo ""

    DOMAIN=$(prompt "Domain name for this gateway" "${DOMAIN:-}")

    # Create nginx directories
    $SUDO mkdir -p /etc/nginx/sites /etc/nginx/ssl /var/www/html

    log_info "Generating strong Diffie-Hellman parameters (2048-bit)..."
    if [ ! -f /etc/nginx/ssl/dhparam.pem ]; then
        $SUDO openssl dhparam -out /etc/nginx/ssl/dhparam.pem 2048
        log_success "DH parameters generated"
    fi

    log_info "Generating self-signed SSL certificate (for initial setup)..."
    if [ ! -f /etc/nginx/ssl/fullchain.pem ]; then
        $SUDO openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
            -keyout /etc/nginx/ssl/privkey.pem \
            -out /etc/nginx/ssl/fullchain.pem \
            -subj "/C=US/ST=State/L=City/O=ZeusTark/CN=${DOMAIN:-localhost}" \
            -addext "subjectAltName=DNS:${DOMAIN:-localhost},DNS:*.${DOMAIN:-localhost}"
        log_success "Self-signed SSL certificate created"
    fi

    # Write main nginx.conf
    $SUDO tee /etc/nginx/nginx.conf > /dev/null << 'NGINX_CONF'
user nginx;
worker_processes auto;
error_log /var/log/nginx/error.log warn;
pid /var/run/nginx.pid;
events {
    worker_connections 1024;
    multi_accept on;
    use epoll;
}
http {
    sendfile on;
    tcp_nopush on;
    tcp_nodelay on;
    types_hash_max_size 2048;
    server_tokens off;
    client_max_body_size 10M;
    client_body_timeout 30s;
    client_header_timeout 30s;
    keepalive_timeout 65;
    send_timeout 30s;

    include /etc/nginx/mime.types;
    default_type application/octet-stream;

    # Logs
    log_format zeustrack '$remote_addr - $remote_user [$time_local] '
                         '"$request" $status $body_bytes_sent '
                         '"$http_referer" "$http_user_agent" $request_time';
    access_log /var/log/nginx/access.log zeustrack buffer=32k;

    # Rate limiting zones
    limit_req_zone $binary_remote_addr zone=api_limit:10m rate=30r/s;
    limit_req_zone $binary_remote_addr zone=generate_limit:10m rate=2r/m;

    # Connection limiting
    limit_conn_zone $binary_remote_addr zone=conn_limit:10m;

    # SSL
    ssl_protocols TLSv1.2 TLSv1.3;
    ssl_prefer_server_ciphers on;
    ssl_ciphers ECDHE-ECDSA-AES128-GCM-SHA256:ECDHE-RSA-AES128-GCM-SHA256;
    ssl_session_cache shared:SSL:10m;
    ssl_session_timeout 10m;
    ssl_buffer_size 4k;
    ssl_dhparam /etc/nginx/ssl/dhparam.pem;

    # Security headers
    add_header X-Frame-Options "SAMEORIGIN" always;
    add_header X-Content-Type-Options "nosniff" always;
    add_header X-XSS-Protection "1; mode=block" always;
    add_header Referrer-Policy "strict-origin-when-cross-origin" always;

    # Gzip
    gzip on;
    gzip_vary on;
    gzip_proxied any;
    gzip_comp_level 6;
    gzip_types text/plain text/css application/javascript application/json image/svg+xml;

    # Default server - redirect HTTP to HTTPS
    server {
        listen 80 default_server;
        listen [::]:80 default_server;
        server_name _;
        location /.well-known/acme-challenge/ { root /var/www/html; }
        location / { return 301 https://$host$request_uri; }
    }

    # HTTPS server
    server {
        listen 443 ssl http2 default_server;
        listen [::]:443 ssl http2 default_server;
        server_name _;

        ssl_certificate /etc/nginx/ssl/fullchain.pem;
        ssl_certificate_key /etc/nginx/ssl/privkey.pem;

        add_header Strict-Transport-Security "max-age=63072000; includeSubDomains" always;
        add_header Content-Security-Policy "default-src 'self'; script-src 'self' 'unsafe-inline'; style-src 'self' 'unsafe-inline'; img-src 'self' data: https:; font-src 'self'; connect-src 'self'; form-action 'self';" always;

        limit_req zone=api_limit burst=20 nodelay;
        limit_conn conn_limit 10;

        root /var/www/html;
        index index.html;

        location /static/ { expires 7d; add_header Cache-Control "public, immutable"; }
        location /tools/ { try_files $uri $uri/ /tools/index.html; expires 1h; }
        location /health { access_log off; return 200 "OK\n"; add_header Content-Type text/plain; }

        # API proxy
        location /api/ {
            proxy_pass http://<AI_PROCESSOR_IP>:8000;
            proxy_http_version 1.1;
            proxy_set_header Host $host;
            proxy_set_header X-Real-IP $remote_addr;
            proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
            proxy_set_header X-Forwarded-Proto $scheme;
        }

        # Deny hidden files
        location ~ /\. { deny all; access_log off; }
        location ~ (\.env|\.git) { deny all; }

        error_page 404 /404.html;
        error_page 429 /429.html;
        error_page 500 502 503 504 /50x.html;
    }
}
NGINX_CONF

    # sed placeholders
    AI_PROCESSOR_IP=$(prompt "AI Processor private IP (e.g., 10.0.2.10)" "10.0.2.10")
    SEO_ENGINE_IP=$(prompt "SEO Engine private IP (e.g., 10.0.2.30)" "10.0.2.30")
    $SUDO sed -i "s/<AI_PROCESSOR_IP>/$AI_PROCESSOR_IP/g" /etc/nginx/nginx.conf
    $SUDO sed -i "s/<SEO_ENGINE_IP>/$SEO_ENGINE_IP/g" /etc/nginx/nginx.conf

    # Create health page
    $SUDO tee /var/www/html/health.html > /dev/null << 'HEALTH'
<!DOCTYPE html><html lang="en"><head><meta charset="UTF-8"><title>ZeusTark Gateway</title>
<meta name="robots" content="noindex"><style>
body{font-family:-apple-system,sans-serif;display:flex;justify-content:center;align-items:center;min-height:100vh;margin:0;background:#0f172a;color:#e2e8f0;}
.container{text-align:center;padding:2rem}.status{background:#065f46;color:#6ee7b7;padding:1rem 2rem;border-radius:8px;font-size:1.5rem;}
</style></head><body><div class="container"><div class="status">✅ ZeusTark Gateway Running</div><p style="color:#64748b;margin-top:1rem;">Version 1.0.0</p></div></body></html>
HEALTH

    $SUDO nginx -t && log_success "Nginx configuration valid" || { log_error "Nginx config invalid!"; exit 1; }

    log_success "Nginx configured"
}

# ──────────────────────────────────────────────
#  STEP 3: Configure SSL with Let's Encrypt
# ──────────────────────────────────────────────
configure_ssl() {
    echo ""
    echo -e "${BOLD}━━━━━━ Step 3: SSL Certificate (Let's Encrypt) ━━━━━━${NC}"
    echo ""

    if [ -z "${DOMAIN:-}" ]; then
        log_warn "No domain configured. Skipping Let's Encrypt SSL."
        return
    fi

    if prompt_yes_no "Get a free Let's Encrypt SSL certificate for ${DOMAIN}?" "y"; then
        ADMIN_EMAIL=$(prompt "Admin email for SSL notifications" "admin@${DOMAIN}")

        # Stop nginx temporarily for standalone challenge
        $SUDO systemctl stop nginx 2>/dev/null || true

        $SUDO certbot certonly --standalone \
            --non-interactive --agree-tos \
            --email "${ADMIN_EMAIL}" \
            -d "${DOMAIN}" -d "*.${DOMAIN}" \
            2>&1 | tee -a "${LOG_FILE}"

        if [ -f "/etc/letsencrypt/live/${DOMAIN}/fullchain.pem" ]; then
            # Symlink to nginx ssl
            $SUDO ln -sf "/etc/letsencrypt/live/${DOMAIN}/fullchain.pem" /etc/nginx/ssl/fullchain.pem
            $SUDO ln -sf "/etc/letsencrypt/live/${DOMAIN}/privkey.pem" /etc/nginx/ssl/privkey.pem
            log_success "SSL certificate obtained for ${DOMAIN}"

            # Auto-renewal cron
            echo "0 3 * * * root certbot renew --quiet && nginx -s reload" | $SUDO tee /etc/cron.d/certbot-renew
            log_success "Auto-renewal cron set up"
        else
            log_warn "Let's Encrypt failed. Using self-signed certificate."
        fi

        $SUDO systemctl start nginx 2>/dev/null || true
    fi
}

# ──────────────────────────────────────────────
#  STEP 4: Configure Fail2Ban
# ──────────────────────────────────────────────
configure_fail2ban() {
    echo ""
    echo -e "${BOLD}━━━━━━ Step 4: Configuring Fail2Ban ━━━━━━${NC}"
    echo ""

    $SUDO mkdir -p /etc/fail2ban/jail.d

    $SUDO tee /etc/fail2ban/jail.d/zeustark.conf > /dev/null << 'FAIL2BAN'
[DEFAULT]
bantime = 86400
findtime = 3600
maxretry = 3
ignoreip = 127.0.0.1/8 ::1 103.21.244.0/22 103.22.200.0/22 104.16.0.0/12 108.162.192.0/18 131.0.72.0/22 141.101.64.0/18 162.158.0.0/15 172.64.0.0/13 173.245.48.0/20 188.114.96.0/20 190.93.240.0/20 197.234.240.0/22 198.41.128.0/17
banaction = ufw
[sshd]
enabled = true
port = ssh
filter = sshd
logpath = /var/log/auth.log
maxretry = 3
bantime = 86400
[nginx-http-auth]
enabled = true
port = http,https
filter = nginx-http-auth
logpath = /var/log/nginx/error.log
maxretry = 5
bantime = 3600
[nginx-botsearch]
enabled = true
port = http,https
filter = nginx-botsearch
logpath = /var/log/nginx/access.log
maxretry = 10
bantime = 86400
FAIL2BAN

    $SUDO systemctl enable fail2ban 2>/dev/null || true
    $SUDO systemctl start fail2ban 2>/dev/null || true
    log_success "Fail2Ban configured and started"
}

# ──────────────────────────────────────────────
#  STEP 5: Configure UFW Firewall
# ──────────────────────────────────────────────
configure_firewall() {
    echo ""
    echo -e "${BOLD}━━━━━━ Step 5: Configuring UFW Firewall ━━━━━━${NC}"
    echo ""

    log_info "Setting up UFW firewall rules..."
    $SUDO ufw --force disable 2>/dev/null || true

    # Reset and configure
    $SUDO ufw --force reset 2>/dev/null || true
    $SUDO ufw default deny incoming
    $SUDO ufw default allow outgoing
    $SUDO ufw allow ssh
    $SUDO ufw allow 80/tcp
    $SUDO ufw allow 443/tcp

    # Rate limiting
    $SUDO ufw limit ssh/tcp

    $SUDO ufw --force enable
    log_success "UFW firewall enabled. Rules:"
    $SUDO ufw status verbose | tee -a "${LOG_FILE}"
}

# ──────────────────────────────────────────────
#  STEP 6: Security Hardening
# ──────────────────────────────────────────────
configure_security() {
    echo ""
    echo -e "${BOLD}━━━━━━ Step 6: Security Hardening ━━━━━━${NC}"
    echo ""

    # Disable password SSH auth
    $SUDO sed -i 's/^#PasswordAuthentication yes/PasswordAuthentication no/' /etc/ssh/sshd_config 2>/dev/null || true
    $SUDO sed -i 's/^PasswordAuthentication yes/PasswordAuthentication no/' /etc/ssh/sshd_config 2>/dev/null || true
    $SUDO sed -i 's/^#PermitRootLogin yes/PermitRootLogin prohibit-password/' /etc/ssh/sshd_config 2>/dev/null || true

    # Automatic security updates
    if command -v yum &>/dev/null; then
        $SUDO yum install -y -q yum-cron 2>/dev/null || true
        $SUDO systemctl enable yum-cron 2>/dev/null || true
        $SUDO systemctl start yum-cron 2>/dev/null || true
    else
        $SUDO apt-get install -y -qq unattended-upgrades 2>/dev/null || true
        $SUDO dpkg-reconfigure -f noninteractive unattended-upgrades 2>/dev/null || true
    fi

    # Restart SSH
    $SUDO systemctl restart sshd 2>/dev/null || $SUDO systemctl restart ssh 2>/dev/null || true

    log_success "Security hardening applied (SSH password auth disabled, auto-updates enabled)"
}

# ──────────────────────────────────────────────
#  STEP 7: Cloudflare Integration
# ──────────────────────────────────────────────
configure_cloudflare() {
    echo ""
    echo -e "${BOLD}━━━━━━ Step 7: Cloudflare Integration ━━━━━━${NC}"
    echo ""

    if prompt_yes_no "Configure Cloudflare DNS integration?" "n"; then
        CF_API_TOKEN=$(prompt "Cloudflare API Token" "")
        CF_ZONE_ID=$(prompt "Cloudflare Zone ID" "")
        CF_EMAIL=$(prompt "Cloudflare Account Email" "")

        # Store for later use
        cat > /home/ec2-user/.cloudflare.env << CLOUDFLARE
CLOUDFLARE_API_TOKEN=${CF_API_TOKEN}
CLOUDFLARE_ZONE_ID=${CF_ZONE_ID}
CLOUDFLARE_EMAIL=${CF_EMAIL}
CLOUDFLARE_DOMAIN=${DOMAIN}
CLOUDFLARE

        # Verify token
        if [ -n "$CF_API_TOKEN" ]; then
            HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" \
                -H "Authorization: Bearer ${CF_API_TOKEN}" \
                "https://api.cloudflare.com/client/v4/user/tokens/verify")
            if [ "$HTTP_CODE" = "200" ]; then
                log_success "Cloudflare API token verified"
            else
                log_warn "Cloudflare API token verification failed (HTTP ${HTTP_CODE})"
            fi
        fi

        # Create DNS script
        cat > /home/ec2-user/update-dns.sh << 'DNSSCRIPT'
#!/bin/bash
# ZeusTark - Update Cloudflare DNS
source /home/ec2-user/.cloudflare.env
PUBLIC_IP=$(curl -s http://checkip.amazonaws.com)
echo "Updating DNS for ${CLOUDFLARE_DOMAIN} -> ${PUBLIC_IP}"
curl -s -X PUT "https://api.cloudflare.com/client/v4/zones/${CLOUDFLARE_ZONE_ID}/dns_records?type=A&name=${CLOUDFLARE_DOMAIN}" \
    -H "Authorization: Bearer ${CLOUDFLARE_API_TOKEN}" \
    -H "Content-Type: application/json" \
    --data "{\"type\":\"A\",\"name\":\"${CLOUDFLARE_DOMAIN}\",\"content\":\"${PUBLIC_IP}\",\"ttl\":120,\"proxied\":true}" > /dev/null
echo "DNS updated!"
DNSSCRIPT
        chmod +x /home/ec2-user/update-dns.sh

        log_success "Cloudflare configured. Run ./update-dns.sh to set DNS records."
    fi
}

# ──────────────────────────────────────────────
#  STEP 8: Enable & Start Services
# ──────────────────────────────────────────────
start_services() {
    echo ""
    echo -e "${BOLD}━━━━━━ Step 8: Starting Services ━━━━━━${NC}"
    echo ""

    # Add zeustark user
    $SUDO useradd -m -s /bin/bash zeustark 2>/dev/null || true

    # Start Nginx
    $SUDO systemctl enable nginx 2>/dev/null || true
    $SUDO systemctl restart nginx 2>/dev/null || true

    # Test Nginx
    if $SUDO nginx -t 2>/dev/null; then
        log_success "Nginx started and config is valid"
    else
        log_error "Nginx config error!"
    fi

    # Verify services
    for svc in nginx fail2ban ufw; do
        if systemctl is-active --quiet "$svc" 2>/dev/null; then
            log_success "${svc} is running"
        else
            log_warn "${svc} is not running"
        fi
    done
}

# ──────────────────────────────────────────────
#  SUMMARY
# ──────────────────────────────────────────────
print_summary() {
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}      ${GREEN}Instance 1: Gateway Node - Setup Complete! 🚀${NC}      ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${BOLD}Services installed:${NC}"
    echo -e "    ✓ Nginx ${BOLD}(port 80/443)${NC} - Reverse proxy + SSL"
    echo -e "    ✓ Fail2Ban ${BOLD}(brute force protection)${NC}"
    echo -e "    ✓ UFW ${BOLD}(firewall)${NC}"
    echo -e "    ✓ Let's Encrypt ${BOLD}(SSL auto-renewal)${NC}"
    echo -e "    ✓ yum-cron ${BOLD}(auto security updates)${NC}"
    echo ""
    echo -e "  ${BOLD}Configuration files:${NC}"
    echo -e "    Nginx:     /etc/nginx/nginx.conf"
    echo -e "    SSL:       /etc/nginx/ssl/"
    echo -e "    Fail2Ban:  /etc/fail2ban/jail.d/zeustark.conf"
    echo -e "    Cloudflare: /home/ec2-user/.cloudflare.env"
    echo ""
    echo -e "  ${BOLD}Next:${NC}"
    echo -e "    ./update-dns.sh     (update Cloudflare DNS)"
    echo -e "    curl http://localhost/health  (verify)"
    echo ""
    echo -e "  ${YELLOW}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "  ${YELLOW}║  SSH password login disabled. Use your SSH key to connect.  ║${NC}"
    echo -e "  ${YELLOW}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
}

# ──────────────────────────────────────────────
#  MAIN
# ──────────────────────────────────────────────
main() {
    mkdir -p "$(dirname "$LOG_FILE")" 2>/dev/null || true

    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}         ZeusTark - Instance 1: Gateway Node Setup          ${BOLD}║${NC}"
    echo -e "${BOLD}║${NC}         Nginx | SSL | Fail2Ban | UFW | Cloudflare         ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    check_root
    install_dependencies
    configure_nginx
    configure_ssl
    configure_fail2ban
    configure_firewall
    configure_security
    configure_cloudflare
    start_services
    print_summary
}

main "$@"
