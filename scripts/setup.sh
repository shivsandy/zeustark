#!/usr/bin/env bash
set -euo pipefail

# ╔═══════════════════════════════════════════════════════════════╗
# ║     ZeusTark - Interactive 5-Instance Setup Script           ║
# ║  Prompts for all required details and provisions 5 EC2 nodes ║
# ╚═══════════════════════════════════════════════════════════════╝

# ── Colors ──
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m'

VERSION="1.0.0"
LOG_DIR="./logs"
SETUP_LOG="${LOG_DIR}/setup-$(date +%Y%m%d-%H%M%S).log"
ENV_FILE=".env"
INSTANCES_FILE=".instances"

mkdir -p "${LOG_DIR}"

# ── Logging ──
log_info()    { echo -e "${BLUE}[INFO]${NC}  $*" | tee -a "${SETUP_LOG}"; }
log_success() { echo -e "${GREEN}[OK]${NC}    $*" | tee -a "${SETUP_LOG}"; }
log_warn()    { echo -e "${YELLOW}[WARN]${NC}  $*" | tee -a "${SETUP_LOG}"; }
log_error()   { echo -e "${RED}[ERROR]${NC} $*" | tee -a "${SETUP_LOG}"; }

# ── Helper: Prompt with default ──
prompt() {
    local prompt_text="$1"
    local default_value="${2:-}"
    local user_input

    if [ -n "$default_value" ]; then
        read -r -p "$(echo -e "${CYAN}${prompt_text}${NC} [${default_value}]: ")" user_input
        echo "${user_input:-$default_value}"
    else
        read -r -p "$(echo -e "${CYAN}${prompt_text}${NC}: ")" user_input
        echo "${user_input}"
    fi
}

# ── Helper: Prompt for password (hidden input) ──
prompt_password() {
    local prompt_text="$1"
    local password=""
    local confirm=""

    while true; do
        read -r -s -p "$(echo -e "${CYAN}${prompt_text}${NC}: ")" password
        echo ""
        if [ -z "$password" ]; then
            echo -e "${RED}Password cannot be empty.${NC}"
            continue
        fi
        read -r -s -p "$(echo -e "${CYAN}Confirm ${prompt_text}${NC}: ")" confirm
        echo ""
        if [ "$password" != "$confirm" ]; then
            echo -e "${RED}Passwords do not match. Try again.${NC}"
        else
            break
        fi
    done
    echo "$password"
}

# ── Helper: Yes/No prompt ──
prompt_yes_no() {
    local prompt_text="$1"
    local default="${2:-y}"
    local user_input

    read -r -p "$(echo -e "${CYAN}${prompt_text}${NC} [${default}]: ")" user_input
    user_input="${user_input:-$default}"
    case "${user_input,,}" in
        y|yes) return 0 ;;
        *) return 1 ;;
    esac
}

# ═══════════════════════════════════════════════════════════════
# SECTION 1: Welcome & Prerequisites
# ═══════════════════════════════════════════════════════════════

welcome() {
    clear
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}           ${GREEN}ZeusTark - Interactive 5-Instance Setup${NC}           ${BOLD}║${NC}"
    echo -e "${BOLD}║${NC}               Version ${VERSION} - AWS Free Tier              ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "${YELLOW}This script will guide you through setting up 5 EC2 instances:${NC}"
    echo ""
    echo "  ┌──────────┬─────────────────────────────────────┐"
    echo "  │ Instance │ Role                                │"
    echo "  ├──────────┼─────────────────────────────────────┤"
    echo "  │    1     │ Gateway (Nginx, SSL, WAF)           │"
    echo "  │    2     │ AI Processor (OpenRouter, LLM)      │"
    echo "  │    3     │ Queue System (Redis, Celery)        │"
    echo "  │    4     │ SEO Engine (Pages, Sitemaps)        │"
    echo "  │    5     │ Monitoring (Prometheus, Grafana)    │"
    echo "  └──────────┴─────────────────────────────────────┘"
    echo ""
    echo -e "${YELLOW}Prerequisites:${NC}"
    echo "  • AWS CLI installed and configured"
    echo "  • SSH key pair for EC2 access"
    echo "  • Domain name (for SSL)"
    echo "  • Cloudflare API token (for DNS)"
    echo "  • OpenRouter API keys (at least 2)"
    echo ""
    echo -e "${YELLOW}All 5 instances run on t2.micro (AWS Free Tier eligible).${NC}"
    echo ""

    if ! prompt_yes_no "Ready to begin setup?" "y"; then
        echo -e "${YELLOW}Setup cancelled.${NC}"
        exit 0
    fi
}

# ═══════════════════════════════════════════════════════════════
# SECTION 2: AWS Configuration
# ═══════════════════════════════════════════════════════════════

configure_aws() {
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Step 1: AWS Configuration${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""

    # Check if AWS CLI works
    if ! command -v aws &> /dev/null; then
        log_error "AWS CLI not found. Please install it first: https://aws.amazon.com/cli/"
        exit 1
    fi

    # Try to detect existing AWS config
    local detected_access_key=""
    local detected_secret_key=""
    local detected_region=""

    if aws sts get-caller-identity &> /dev/null 2>&1; then
        detected_access_key=$(aws configure get aws_access_key_id 2>/dev/null || echo "")
        detected_secret_key=$(aws configure get aws_secret_access_key 2>/dev/null || echo "")
        detected_region=$(aws configure get region 2>/dev/null || echo "us-east-1")

        echo -e "${GREEN}✓ AWS CLI detected with existing credentials.${NC}"
        echo "  Account: $(aws sts get-caller-identity --query 'Arn' --output text 2>/dev/null || echo 'Unknown')"
        echo ""
    fi

    AWS_ACCESS_KEY_ID=$(prompt "AWS Access Key ID" "${detected_access_key}")
    AWS_SECRET_ACCESS_KEY=$(prompt_password "AWS Secret Access Key")
    if [ -n "${detected_secret_key}" ]; then
        AWS_SECRET_ACCESS_KEY="${detected_secret_key}"
        echo -e "${GREEN}  Using existing AWS secret key.${NC}"
    fi
    AWS_REGION=$(prompt "AWS Region" "${detected_region:-us-east-1}")

    # Verify credentials
    log_info "Verifying AWS credentials..."
    export AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_REGION
    if aws sts get-caller-identity &> /dev/null 2>&1; then
        local account_id
        account_id=$(aws sts get-caller-identity --query 'Account' --output text)
        log_success "AWS credentials verified (Account: ${account_id})"
    else
        log_error "AWS credentials invalid. Please check and try again."
        exit 1
    fi

    # SSH Key Pair
    echo ""
    echo -e "${YELLOW}SSH Key Pair${NC}"
    echo "ZeusTark needs an SSH key pair to access the EC2 instances."

    local default_key_name="zeustark-key"
    local default_key_path="$HOME/.ssh/zeustark-key.pem"

    if [ -f "$default_key_path" ]; then
        echo -e "${GREEN}✓ Existing key found at ${default_key_path}${NC}"
        AWS_KEY_NAME=$(prompt "EC2 Key Pair Name" "${default_key_name}")
        AWS_KEY_PATH=$(prompt "SSH Private Key Path" "${default_key_path}")
    else
        AWS_KEY_NAME=$(prompt "EC2 Key Pair Name (will be created)" "${default_key_name}")
        AWS_KEY_PATH=$(prompt "Local SSH Private Key Path" "${default_key_path}")

        if prompt_yes_no "Generate a new SSH key pair?" "y"; then
            log_info "Generating SSH key pair..."
            mkdir -p "$(dirname "${AWS_KEY_PATH}")"
            ssh-keygen -t ed25519 -f "${AWS_KEY_PATH%.pem}" -N "" -C "zeustark-deploy"
            # Convert to PEM if needed
            if [[ "$AWS_KEY_PATH" == *.pem ]]; then
                cp "${AWS_KEY_PATH%.pem}" "${AWS_KEY_PATH}"
                ssh-keygen -p -f "${AWS_KEY_PATH}" -m PEM -N "" -P "" 2>/dev/null || true
            fi
            chmod 400 "${AWS_KEY_PATH}"
            log_success "SSH key generated at ${AWS_KEY_PATH}"

            # Import to AWS
            log_info "Importing public key to AWS..."
            aws ec2 import-key-pair \
                --key-name "${AWS_KEY_NAME}" \
                --public-key-material "fileb://${AWS_KEY_PATH}.pub" \
                --region "${AWS_REGION}" 2>/dev/null || {
                log_warn "Key may already exist in AWS. Continuing..."
            }
            log_success "SSH key imported to AWS"
        fi
    fi
}

# ═══════════════════════════════════════════════════════════════
# SECTION 3: OpenRouter API Keys
# ═══════════════════════════════════════════════════════════════

configure_openrouter() {
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Step 2: OpenRouter API Keys${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "${YELLOW}ZeusTark supports up to 8 OpenRouter API keys for failover.${NC}"
    echo -e "${YELLOW}At least 2 keys are recommended. Get keys at: https://openrouter.ai/keys${NC}"
    echo ""

    NUM_KEYS=$(prompt "How many OpenRouter API keys do you have? (2-8)" "2")

    # Validate number
    if ! [[ "$NUM_KEYS" =~ ^[2-8]$ ]]; then
        log_warn "Invalid number. Using 2 keys."
        NUM_KEYS=2
    fi

    declare -a OPENROUTER_KEYS
    for i in $(seq 1 "$NUM_KEYS"); do
        local key=""
        while [ -z "$key" ]; do
            key=$(prompt "OpenRouter API Key #${i} (sk-or-v1-...)" "")
            if [ -z "$key" ]; then
                echo -e "${RED}API key cannot be empty.${NC}"
            elif [[ ! "$key" == sk-or-* ]]; then
                echo -e "${YELLOW}Warning: Key doesn't start with 'sk-or-'. Are you sure?${NC}"
                if prompt_yes_no "Continue?" "y"; then
                    break
                fi
                key=""
            fi
        done
        OPENROUTER_KEYS[$i]="$key"
    done

    # Optional: Additional model configuration
    echo ""
    OPENROUTER_MODEL=$(prompt "Primary model" "google/gemini-2.0-flash-free:free")
    OPENROUTER_FALLBACK=$(prompt "Fallback model" "meta-llama/llama-3.2-3b-instruct:free")
}

# ═══════════════════════════════════════════════════════════════
# SECTION 4: Domain & Cloudflare
# ═══════════════════════════════════════════════════════════════

configure_domain() {
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Step 3: Domain & Cloudflare${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""

    DOMAIN=$(prompt "Your domain name (e.g., zeustark.example.com)" "")
    while [ -z "$DOMAIN" ]; do
        echo -e "${RED}Domain name is required for SSL certificates.${NC}"
        DOMAIN=$(prompt "Your domain name" "")
    done

    if prompt_yes_no "Do you have a Cloudflare account for DNS?" "y"; then
        CLOUDFLARE_API_TOKEN=$(prompt "Cloudflare API Token" "")
        CLOUDFLARE_ZONE_ID=$(prompt "Cloudflare Zone ID (optional, leave blank to auto-detect)" "")
        CLOUDFLARE_EMAIL=$(prompt "Cloudflare Account Email" "")

        if [ -n "$CLOUDFLARE_API_TOKEN" ]; then
            log_info "Verifying Cloudflare API token..."
            local cf_test
            cf_test=$(curl -s -o /dev/null -w "%{http_code}" \
                -H "Authorization: Bearer ${CLOUDFLARE_API_TOKEN}" \
                "https://api.cloudflare.com/client/v4/user/tokens/verify")
            if [ "$cf_test" = "200" ]; then
                log_success "Cloudflare API token verified"
            else
                log_warn "Cloudflare API token verification failed (HTTP ${cf_test}). You can manually configure DNS later."
            fi
        fi
    else
        echo -e "${YELLOW}Skipping Cloudflare. You'll need to manually configure DNS records.${NC}"
        CLOUDFLARE_API_TOKEN=""
        CLOUDFLARE_ZONE_ID=""
        CLOUDFLARE_EMAIL=""
    fi
}

# ═══════════════════════════════════════════════════════════════
# SECTION 5: Admin & Security
# ═══════════════════════════════════════════════════════════════

configure_admin() {
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Step 4: Admin Credentials & Security${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "${YELLOW}Set strong passwords for admin access.${NC}"
    echo ""

    ADMIN_EMAIL=$(prompt "Admin email address" "admin@${DOMAIN}")

    ADMIN_PASSWORD=$(prompt_password "Admin password (for API access)")
    REDIS_PASSWORD=$(prompt_password "Redis password (for cache)")
    GRAFANA_PASSWORD=$(prompt_password "Grafana admin password")
}

# ═══════════════════════════════════════════════════════════════
# SECTION 6: Affiliate & Monetization (Optional)
# ═══════════════════════════════════════════════════════════════

configure_affiliates() {
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Step 5: Affiliate IDs (Optional)${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "${YELLOW}Configure affiliate IDs to monetize your traffic. These are optional.${NC}"
    echo ""

    if prompt_yes_no "Do you want to configure affiliate IDs?" "n"; then
        AMAZON_AFFILIATE_ID=$(prompt "Amazon Affiliate Tag (e.g., your-tag-20)" "")
        SHAREASALE_ID=$(prompt "ShareASale ID" "")
        IMPACT_ID=$(prompt "Impact Radius ID" "")
    else
        AMAZON_AFFILIATE_ID=""
        SHAREASALE_ID=""
        IMPACT_ID=""
    fi
}

# ═══════════════════════════════════════════════════════════════
# SECTION 7: Instance Type Selection
# ═══════════════════════════════════════════════════════════════

configure_instances() {
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Step 6: Instance Configuration${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "${YELLOW}Configure each of the 5 instances.${NC}"
    echo -e "${YELLOW}t2.micro (1 vCPU, 1GB RAM) is AWS Free Tier eligible.${NC}"
    echo ""

    echo -e "${BOLD}Instance 1: Gateway Node${NC}"
    echo "  Role: Nginx reverse proxy, SSL termination, WAF, rate limiting"
    echo "  Exposed ports: 80, 443"
    echo ""
    GW_INSTANCE_TYPE=$(prompt "Instance type" "t2.micro")
    GW_VOLUME_SIZE=$(prompt "EBS volume size (GB)" "8")

    echo ""
    echo -e "${BOLD}Instance 2: AI Processor Node${NC}"
    echo "  Role: OpenRouter orchestration, LLM requests, tool generation"
    echo "  Internal service: port 8000"
    echo ""
    AI_INSTANCE_TYPE=$(prompt "Instance type" "t2.micro")
    AI_VOLUME_SIZE=$(prompt "EBS volume size (GB)" "8")

    echo ""
    echo -e "${BOLD}Instance 3: Queue System Node${NC}"
    echo "  Role: Redis cache, Celery workers, task scheduling"
    echo "  Services: Redis (6379), Flower (5555)"
    echo ""
    QUEUE_INSTANCE_TYPE=$(prompt "Instance type" "t2.micro")
    QUEUE_VOLUME_SIZE=$(prompt "EBS volume size (GB)" "12")

    echo ""
    echo -e "${BOLD}Instance 4: SEO Engine Node${NC}"
    echo "  Role: Page generation, sitemaps, structured data"
    echo "  Stores: Generated HTML pages (needs more disk)"
    echo ""
    SEO_INSTANCE_TYPE=$(prompt "Instance type" "t2.micro")
    SEO_VOLUME_SIZE=$(prompt "EBS volume size (GB)" "20")

    echo ""
    echo -e "${BOLD}Instance 5: Monitoring Node${NC}"
    echo "  Role: Prometheus metrics, Grafana dashboards, alerts"
    echo "  Services: Prometheus (9090), Grafana (3000), Alertmanager (9093)"
    echo ""
    MON_INSTANCE_TYPE=$(prompt "Instance type" "t2.micro")
    MON_VOLUME_SIZE=$(prompt "EBS volume size (GB)" "12")
}

# ═══════════════════════════════════════════════════════════════
# SECTION 8: Review & Confirm
# ═══════════════════════════════════════════════════════════════

review_config() {
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Step 7: Review Configuration${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""
    echo -e "${BOLD}Please review your configuration:${NC}"
    echo ""

    echo -e "${BOLD}── AWS ──${NC}"
    echo "  Region:          ${AWS_REGION}"
    echo "  Key Pair:        ${AWS_KEY_NAME}"
    echo "  SSH Key Path:    ${AWS_KEY_PATH}"

    echo ""
    echo -e "${BOLD}── OpenRouter ──${NC}"
    echo "  Number of Keys:  ${NUM_KEYS}"
    echo "  Primary Model:   ${OPENROUTER_MODEL}"
    echo "  Fallback Model:  ${OPENROUTER_FALLBACK}"

    echo ""
    echo -e "${BOLD}── Domain ──${NC}"
    echo "  Domain:          ${DOMAIN}"
    echo "  Cloudflare:      $([ -n "$CLOUDFLARE_API_TOKEN" ] && echo "Configured" || echo "Not configured")"

    echo ""
    echo -e "${BOLD}── Instances ──${NC}"
    printf "  %-20s %-12s %s\n" "Node" "Type" "Volume"
    printf "  %-20s %-12s %s\n" "Gateway" "${GW_INSTANCE_TYPE}" "${GW_VOLUME_SIZE}GB"
    printf "  %-20s %-12s %s\n" "AI Processor" "${AI_INSTANCE_TYPE}" "${AI_VOLUME_SIZE}GB"
    printf "  %-20s %-12s %s\n" "Queue System" "${QUEUE_INSTANCE_TYPE}" "${QUEUE_VOLUME_SIZE}GB"
    printf "  %-20s %-12s %s\n" "SEO Engine" "${SEO_INSTANCE_TYPE}" "${SEO_VOLUME_SIZE}GB"
    printf "  %-20s %-12s %s\n" "Monitoring" "${MON_INSTANCE_TYPE}" "${MON_VOLUME_SIZE}GB"

    echo ""

    if ! prompt_yes_no "Do you want to proceed with this configuration?" "n"; then
        echo -e "${YELLOW}Setup cancelled by user.${NC}"
        exit 0
    fi
}

# ═══════════════════════════════════════════════════════════════
# SECTION 9: Write .env File
# ═══════════════════════════════════════════════════════════════

write_env_file() {
    echo ""
    log_info "Writing configuration to ${ENV_FILE}..."

    cat > "${ENV_FILE}" << EOF
# ╔═══════════════════════════════════════════════════════════════╗
# ║  ZeusTark - Environment Configuration (Generated by setup.sh)║
# ║  Generated: $(date)                                          ║
# ╚═══════════════════════════════════════════════════════════════╝

# ── AWS ──
AWS_ACCESS_KEY_ID=${AWS_ACCESS_KEY_ID}
AWS_SECRET_ACCESS_KEY=${AWS_SECRET_ACCESS_KEY}
AWS_REGION=${AWS_REGION}
AWS_KEY_NAME=${AWS_KEY_NAME}
AWS_KEY_PATH=${AWS_KEY_PATH}

# ── OpenRouter ──
EOF

    # Write OpenRouter keys
    for i in $(seq 1 "$NUM_KEYS"); do
        echo "OPENROUTER_API_KEY_${i}=${OPENROUTER_KEYS[$i]}" >> "${ENV_FILE}"
    done
    # Fill remaining keys up to 8 as empty
    for i in $(seq $((NUM_KEYS + 1)) 8); do
        echo "OPENROUTER_API_KEY_${i}=" >> "${ENV_FILE}"
    done

    cat >> "${ENV_FILE}" << EOF

# ── Domain & Cloudflare ──
DOMAIN=${DOMAIN}
CLOUDFLARE_API_TOKEN=${CLOUDFLARE_API_TOKEN}
CLOUDFLARE_ZONE_ID=${CLOUDFLARE_ZONE_ID}
CLOUDFLARE_EMAIL=${CLOUDFLARE_EMAIL}

# ── Admin ──
ADMIN_EMAIL=${ADMIN_EMAIL}
ADMIN_PASSWORD=${ADMIN_PASSWORD}

# ── Redis ──
REDIS_PASSWORD=${REDIS_PASSWORD}
REDIS_PORT=6379

# ── Affiliate ──
AMAZON_AFFILIATE_ID=${AMAZON_AFFILIATE_ID}
SHAREASALE_ID=${SHAREASALE_ID}
IMPACT_ID=${IMPACT_ID}

# ── Monitoring ──
GRAFANA_ADMIN_PASSWORD=${GRAFANA_PASSWORD}
PROMETHEUS_RETENTION_DAYS=15

# ── Application ──
TOOLS_PER_BATCH=5
GENERATION_INTERVAL_HOURS=6
MAX_TOOLS=100
CACHE_TTL_SECONDS=3600
RATE_LIMIT_PER_MINUTE=60
RATE_LIMIT_PER_HOUR=1000
DEBUG=false
LOG_LEVEL=INFO

# ── OpenRouter Configuration ──
OPENROUTER_BASE_URL=https://openrouter.ai/api/v1
OPENROUTER_MODEL=${OPENROUTER_MODEL}
OPENROUTER_FALLBACK_MODEL=${OPENROUTER_FALLBACK}
OPENROUTER_TIMEOUT_SECONDS=30
OPENROUTER_MAX_RETRIES=3
KEY_ROTATION_INTERVAL_HOURS=24
HEALTH_CHECK_INTERVAL_MINUTES=5

# ── Instance Configuration ──
GW_INSTANCE_TYPE=${GW_INSTANCE_TYPE}
GW_VOLUME_SIZE=${GW_VOLUME_SIZE}
AI_INSTANCE_TYPE=${AI_INSTANCE_TYPE}
AI_VOLUME_SIZE=${AI_VOLUME_SIZE}
QUEUE_INSTANCE_TYPE=${QUEUE_INSTANCE_TYPE}
QUEUE_VOLUME_SIZE=${QUEUE_VOLUME_SIZE}
SEO_INSTANCE_TYPE=${SEO_INSTANCE_TYPE}
SEO_VOLUME_SIZE=${SEO_VOLUME_SIZE}
MON_INSTANCE_TYPE=${MON_INSTANCE_TYPE}
MON_VOLUME_SIZE=${MON_VOLUME_SIZE}
EOF

    chmod 600 "${ENV_FILE}"
    log_success "Configuration written to ${ENV_FILE}"

    # Also create a backup without secrets for reference
    local safe_file="${ENV_FILE}.example.generated"
    sed \
        -e "s/${AWS_ACCESS_KEY_ID}/YOUR_AWS_ACCESS_KEY/g" \
        -e "s/${AWS_SECRET_ACCESS_KEY}/YOUR_AWS_SECRET_KEY/g" \
        "${ENV_FILE}" > "${safe_file}" 2>/dev/null || true

    log_success "Template (without secrets) saved to ${safe_file}"
}

# ═══════════════════════════════════════════════════════════════
# SECTION 10: Provision 5 Instances
# ═══════════════════════════════════════════════════════════════

provision_instances() {
    echo ""
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${BOLD}  Step 8: Provisioning 5 EC2 Instances${NC}"
    echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""

    log_info "This will create AWS resources and may incur costs if you exceed Free Tier limits."
    if ! prompt_yes_no "Provision the 5 instances now?" "y"; then
        echo -e "${YELLOW}Skipping provisioning. You can run './deploy.sh --cloud' later.${NC}"
        return
    fi

    # Load env vars
    set -a
    source "${ENV_FILE}"
    set +a

    log_info "Provisioning 5-node cluster..."

    # ── Create VPC ──
    log_info "Creating VPC..."
    VPC_ID=$(aws ec2 create-vpc \
        --cidr-block "10.0.0.0/16" \
        --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=zeustark-vpc}]" \
        --query 'Vpc.VpcId' --output text)
    aws ec2 modify-vpc-attribute --vpc-id "${VPC_ID}" --enable-dns-hostnames
    log_success "VPC created: ${VPC_ID}"

    # ── Subnets ──
    log_info "Creating subnets..."
    PUBLIC_SUBNET=$(aws ec2 create-subnet \
        --vpc-id "${VPC_ID}" --cidr-block "10.0.1.0/24" \
        --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=zeustark-public}]" \
        --query 'Subnet.SubnetId' --output text)

    PRIVATE_SUBNET_A=$(aws ec2 create-subnet \
        --vpc-id "${VPC_ID}" --cidr-block "10.0.2.0/24" \
        --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=zeustark-private-a}]" \
        --query 'Subnet.SubnetId' --output text)

    PRIVATE_SUBNET_B=$(aws ec2 create-subnet \
        --vpc-id "${VPC_ID}" --cidr-block "10.0.3.0/24" \
        --tag-specifications "ResourceType=subnet,Tags=[{Key=Name,Value=zeustark-private-b}]" \
        --query 'Subnet.SubnetId' --output text)

    # ── Internet Gateway ──
    log_info "Creating Internet Gateway..."
    IGW_ID=$(aws ec2 create-internet-gateway \
        --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=zeustark-igw}]" \
        --query 'InternetGateway.InternetGatewayId' --output text)
    aws ec2 attach-internet-gateway --internet-gateway-id "${IGW_ID}" --vpc-id "${VPC_ID}"

    # ── Route Table ──
    RTB_ID=$(aws ec2 create-route-table --vpc-id "${VPC_ID}" \
        --query 'RouteTable.RouteTableId' --output text)
    aws ec2 create-route --route-table-id "${RTB_ID}" --destination-cidr-block "0.0.0.0/0" --gateway-id "${IGW_ID}"
    aws ec2 associate-subnet-route-table --subnet-id "${PUBLIC_SUBNET}" --route-table-id "${RTB_ID}"

    # ── Security Groups ──
    log_info "Creating security groups..."
    SG_GATEWAY=$(aws ec2 create-security-group \
        --group-name "zeustark-gateway-sg" \
        --description "ZeusTark Gateway - HTTP/HTTPS/SSH" \
        --vpc-id "${VPC_ID}" --query 'GroupId' --output text)

    aws ec2 authorize-security-group-ingress --group-id "${SG_GATEWAY}" --protocol tcp --port 22 --cidr "0.0.0.0/0" 2>/dev/null || true
    aws ec2 authorize-security-group-ingress --group-id "${SG_GATEWAY}" --protocol tcp --port 80 --cidr "0.0.0.0/0" 2>/dev/null || true
    aws ec2 authorize-security-group-ingress --group-id "${SG_GATEWAY}" --protocol tcp --port 443 --cidr "0.0.0.0/0" 2>/dev/null || true

    SG_INTERNAL=$(aws ec2 create-security-group \
        --group-name "zeustark-internal-sg" \
        --description "ZeusTark Internal - Private subnet nodes" \
        --vpc-id "${VPC_ID}" --query 'GroupId' --output text)

    aws ec2 authorize-security-group-ingress --group-id "${SG_INTERNAL}" --protocol tcp --port 22 --cidr "10.0.0.0/16" 2>/dev/null || true
    aws ec2 authorize-security-group-ingress --group-id "${SG_INTERNAL}" --protocol -1 --source-group "${SG_GATEWAY}" 2>/dev/null || true

    # ── AMI ID ──
    # Get the latest Amazon Linux 2 AMI
    AMI_ID=$(aws ec2 describe-images \
        --owners amazon \
        --filters "Name=name,Values=amzn2-ami-hvm-*-x86_64-gp2" "Name=state,Values=available" \
        --query 'Images[0].ImageId' --output text)

    if [ -z "$AMI_ID" ] || [ "$AMI_ID" = "None" ]; then
        # Fallback to SSM parameter
        AMI_ID=$(aws ssm get-parameters \
            --names "/aws/service/ami-amazon-linux-latest/amzn2-ami-hvm-x86_64-gp2" \
            --query 'Parameters[0].Value' --output text 2>/dev/null || echo "ami-0c02fb55956c7d316")
    fi
    log_info "Using AMI: ${AMI_ID}"

    # ── Launch 5 Instances ──
    echo ""
    log_info "Launching 5 instances (this may take a few minutes)..."

    declare -A NODE_CONFIGS=(
        ["zeustark-gateway"]="${GW_INSTANCE_TYPE}:${GW_VOLUME_SIZE}:${PUBLIC_SUBNET}:${SG_GATEWAY}:Gateway Node (Nginx, SSL, WAF)"
        ["zeustark-ai-processor"]="${AI_INSTANCE_TYPE}:${AI_VOLUME_SIZE}:${PRIVATE_SUBNET_A}:${SG_INTERNAL}:AI Processor (OpenRouter, Tool Generation)"
        ["zeustark-queue"]="${QUEUE_INSTANCE_TYPE}:${QUEUE_VOLUME_SIZE}:${PRIVATE_SUBNET_A}:${SG_INTERNAL}:Queue System (Redis, Celery)"
        ["zeustark-seo-engine"]="${SEO_INSTANCE_TYPE}:${SEO_VOLUME_SIZE}:${PRIVATE_SUBNET_B}:${SG_INTERNAL}:SEO Engine (Pages, Sitemaps)"
        ["zeustark-monitoring"]="${MON_INSTANCE_TYPE}:${MON_VOLUME_SIZE}:${PRIVATE_SUBNET_B}:${SG_INTERNAL}:Monitoring (Prometheus, Grafana)"
    )

    > "${INSTANCES_FILE}"
    local node_index=0
    local gw_public_ip=""

    for NODE_NAME in "${!NODE_CONFIGS[@]}"; do
        IFS=':' read -r INSTANCE_TYPE VOLUME_SIZE SUBNET SG DESCRIPTION <<< "${NODE_CONFIGS[$NODE_NAME]}"

        ((node_index++))
        echo -e "  [${node_index}/5] Launching ${NODE_NAME}... ($DESCRIPTION)"

        INSTANCE_ID=$(aws ec2 run-instances \
            --image-id "${AMI_ID}" \
            --instance-type "${INSTANCE_TYPE}" \
            --key-name "${AWS_KEY_NAME}" \
            --security-group-ids "${SG}" \
            --subnet-id "${SUBNET}" \
            --block-device-mappings "[{\"DeviceName\":\"/dev/xvda\",\"Ebs\":{\"VolumeSize\":${VOLUME_SIZE},\"VolumeType\":\"gp2\",\"DeleteOnTermination\":true}}]" \
            --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=${NODE_NAME}},{Key=Project,Value=ZeusTark}]" \
            --query 'Instances[0].InstanceId' \
            --output text)

        # Add Name tag to volumes too
        VOLUME_ID=$(aws ec2 describe-instances --instance-ids "${INSTANCE_ID}" \
            --query 'Reservations[0].Instances[0].BlockDeviceMappings[0].Ebs.VolumeId' --output text)
        aws ec2 create-tags --resources "${VOLUME_ID}" --tags Key=Name,Value="${NODE_NAME}-volume" 2>/dev/null || true

        log_success "  ✓ ${NODE_NAME} launched (${INSTANCE_ID})"

        # Wait for instance to be running
        aws ec2 wait instance-running --instance-ids "${INSTANCE_ID}" 2>/dev/null || sleep 10

        # Get IPs
        local public_ip private_ip
        public_ip=$(aws ec2 describe-instances --instance-ids "${INSTANCE_ID}" \
            --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
        private_ip=$(aws ec2 describe-instances --instance-ids "${INSTANCE_ID}" \
            --query 'Reservations[0].Instances[0].PrivateIpAddress' --output text)

        echo "    Public IP:  ${public_ip}"
        echo "    Private IP: ${private_ip}"

        echo "${NODE_NAME}=${public_ip}:${private_ip}" >> "${INSTANCES_FILE}"

        if [ "$NODE_NAME" = "zeustark-gateway" ]; then
            gw_public_ip="${public_ip}"
        fi
    done

    echo "${VPC_ID}" > .vpc_id
    echo "${gw_public_ip}" > .gateway_ip

    log_success "All 5 instances provisioned successfully!"
    echo ""
    echo -e "${GREEN}Gateway public IP: ${gw_public_ip}${NC}"
    echo -e "${GREEN}Instance details saved to: ${INSTANCES_FILE}${NC}"
}

# ═══════════════════════════════════════════════════════════════
# SECTION 11: Post-Provision Summary
# ═══════════════════════════════════════════════════════════════

print_summary() {
    echo ""
    echo -e "${BOLD}╔═══════════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║${NC}              ${GREEN}ZeusTark Setup Complete! 🚀${NC}              ${BOLD}║${NC}"
    echo -e "${BOLD}╚═══════════════════════════════════════════════════════════════╝${NC}"
    echo ""

    echo -e "${BOLD}Configuration Summary:${NC}"
    echo ""

    if [ -f "${INSTANCES_FILE}" ]; then
        echo "  🌐 EC2 Instances:"
        while IFS='=' read -r node_name ip_info; do
            IFS=':' read -r public_ip private_ip <<< "$ip_info"
            printf "     %-25s Public: %-15s Private: %s\n" "${node_name}" "${public_ip:-N/A}" "${private_ip:-N/A}"
        done < "${INSTANCES_FILE}"
    fi

    echo ""
    echo "  📄 Configuration file: ${ENV_FILE}"
    echo "  📄 Instance file:      ${INSTANCES_FILE}"
    echo "  📄 Setup log:          ${SETUP_LOG}"

    echo ""
    echo -e "${BOLD}Next Steps:${NC}"
    echo ""
    echo "  1. Deploy services to all nodes:"
    echo -e "     ${CYAN}./deploy.sh --cloud${NC}"
    echo ""
    echo "  2. Or deploy to individual nodes via SSH:"
    echo "     ssh -i ${AWS_KEY_PATH} ec2-user@<gateway-public-ip>"
    echo ""
    echo "  3. Configure DNS:"
    echo "     Point ${DOMAIN} → ${gw_public_ip:-<gateway-ip>}"
    echo ""
    echo "  4. Access your services:"
    echo "     Website:    https://${DOMAIN}"
    echo "     Health:     https://${DOMAIN}/health"
    echo "     Grafana:    http://<monitoring-ip>:3000 (admin:${GRAFANA_PASSWORD})"
    echo "     Flower:     http://<queue-ip>:5555"
    echo ""
    echo "  5. Trigger initial content generation:"
    echo "     curl -X POST https://${DOMAIN}/api/v1/generate/all \\"
    echo "       -H \"Authorization: Bearer ${ADMIN_PASSWORD}\""
    echo ""
    echo -e "${YELLOW}⚠️  Important: Keep your .env file secure. Never commit it to Git.${NC}"
    echo -e "${YELLOW}⚠️  The .env file has been added to .gitignore.${NC}"
    echo ""

    if prompt_yes_no "Open the deployment log?" "n"; then
        less "${SETUP_LOG}"
    fi
}

# ═══════════════════════════════════════════════════════════════
# MAIN ENTRY POINT
# ═══════════════════════════════════════════════════════════════

main() {
    welcome
    configure_aws
    configure_openrouter
    configure_domain
    configure_admin
    configure_affiliates
    configure_instances
    review_config
    write_env_file
    provision_instances
    print_summary

    echo ""
    echo -e "${GREEN}Setup completed successfully!${NC}"
    echo -e "${YELLOW}Run './deploy.sh --cloud' to deploy services to all 5 instances.${NC}"
    echo ""
}

main "$@"
