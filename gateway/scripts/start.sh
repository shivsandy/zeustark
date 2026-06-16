#!/bin/bash
set -euo pipefail

# ╔═══════════════════════════════════════════════════════════════╗
# ║           ZeusTark - Gateway Node Startup Script              ║
# ╚═══════════════════════════════════════════════════════════════╝

echo "[INFO] Starting ZeusTark Gateway Node..."

# ── Generate SSL certificates if not present ──
if [ ! -f /etc/nginx/ssl/fullchain.pem ]; then
    echo "[INFO] Generating self-signed SSL certificate for development..."
    mkdir -p /etc/nginx/ssl
    openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
        -keyout /etc/nginx/ssl/privkey.pem \
        -out /etc/nginx/ssl/fullchain.pem \
        -subj "/C=US/ST=State/L=City/O=ZeusTark/CN=${DOMAIN:-localhost}" \
        -addext "subjectAltName=DNS:${DOMAIN:-localhost},DNS:*.${DOMAIN:-localhost},DNS:localhost"

    # Generate DH parameters
    openssl dhparam -out /etc/nginx/ssl/dhparam.pem 2048
fi

# ── Apply template variables to nginx config ──
echo "[INFO] Applying configuration templates..."
if [ -n "${DOMAIN:-}" ]; then
    sed -i "s/{{DOMAIN}}/${DOMAIN}/g" /etc/nginx/sites/default.conf
fi

# ── Create .htpasswd for monitoring access ──
if [ ! -f /etc/nginx/.htpasswd ] && [ -n "${ADMIN_PASSWORD:-}" ]; then
    echo "admin:$(openssl passwd -apr1 ${ADMIN_PASSWORD})" > /etc/nginx/.htpasswd
fi

# ── Start Fail2Ban ──
echo "[INFO] Starting Fail2Ban..."
fail2ban-client -x start || echo "[WARN] Fail2Ban failed to start"

# ── Start Nginx ──
echo "[INFO] Starting Nginx..."
nginx -g "daemon off;"
