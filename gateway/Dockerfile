FROM nginx:1.27-alpine

# Install dependencies
RUN apk add --no-cache \
    curl \
    certbot \
    certbot-nginx \
    openssl \
    bash \
    py3-pip \
    fail2ban \
    tzdata

# Create directories
RUN mkdir -p /etc/nginx/sites \
    /etc/nginx/ssl \
    /var/www/html \
    /var/log/nginx \
    /var/log/fail2ban \
    /etc/fail2ban/jail.d \
    /scripts

# Copy configuration files
COPY nginx/nginx.conf /etc/nginx/nginx.conf
COPY nginx/sites/ /etc/nginx/sites/
COPY nginx/ssl/ /etc/nginx/ssl/
COPY scripts/ /scripts/

# Copy security configurations
COPY security/fail2ban/jail.local /etc/fail2ban/jail.d/zeustark.conf
COPY security/ufw/ /etc/ufw/

# Copy health check page
COPY html/ /var/www/html/

# Make scripts executable
RUN chmod +x /scripts/*.sh

# Setup cron for SSL renewal
RUN echo "0 3 * * * root /scripts/renew-ssl.sh" > /etc/cron.d/ssl-renewal

# Expose ports
EXPOSE 80 443

# Health check
HEALTHCHECK --interval=30s --timeout=10s --retries=3 \
    CMD curl -f http://localhost/health || exit 1

# Start services
CMD ["/bin/bash", "/scripts/start.sh"]
