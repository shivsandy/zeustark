#!/bin/bash
set -euo pipefail

# ╔═══════════════════════════════════════════════════════════════╗
# ║           ZeusTark - SSL Certificate Renewal Script           ║
# ╚═══════════════════════════════════════════════════════════════╝

LOG_FILE="/var/log/ssl-renewal.log"
echo "[$(date)] Starting SSL renewal check..." >> "${LOG_FILE}"

# Renew certificates
certbot renew --quiet --non-interactive 2>&1 | tee -a "${LOG_FILE}"

# Reload Nginx if certificates were renewed
if systemctl is-active --quiet nginx 2>/dev/null || pidof nginx > /dev/null; then
    nginx -s reload 2>&1 | tee -a "${LOG_FILE}"
    echo "[$(date)] Nginx reloaded successfully" >> "${LOG_FILE}"
fi

echo "[$(date)] SSL renewal check complete" >> "${LOG_FILE}"
