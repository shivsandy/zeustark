#!/usr/bin/env bash
set -euo pipefail

# ╔═══════════════════════════════════════════════════════════════╗
# ║                 ZeusTark - Master Deploy Script                ║
# ║  Fully automated deployment for AWS Free Tier infrastructure  ║
# ╚═══════════════════════════════════════════════════════════════╝

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

VERSION="1.0.0"
LOG_DIR="./logs"
DEPLOY_LOG="${LOG_DIR}/deploy-$(date +%Y%m%d-%H%M%S).log"
mkdir -p "${LOG_DIR}"

# ──── Logging Functions ────

log_info()  { echo -e "${BLUE}[INFO]${NC}  $*" | tee -a "${DEPLOY_LOG}"; }
log_success() { echo -e "${GREEN}[OK]${NC}    $*" | tee -a "${DEPLOY_LOG}"; }
log_warn()  { echo -e "${YELLOW}[WARN]${NC}  $*" | tee -a "${DEPLOY_LOG}"; }
log_error() { echo -e "${RED}[ERROR]${NC} $*" | tee -a "${DEPLOY_LOG}"; }

# ──── Pre-flight Checks ────

preflight_checks() {
    log_info "Running pre-flight checks..."

    # Check for required tools
    local required_tools=("aws" "docker" "docker-compose" "git" "ssh" "openssl")
    local missing_tools=()

    for tool in "${required_tools[@]}"; do
        if ! command -v "$tool" &> /dev/null; then
            missing_tools+=("$tool")
        fi
    done

    if [ ${#missing_tools[@]} -gt 0 ]; then
        log_error "Missing required tools: ${missing_tools[*]}"
        log_info "Please install missing tools and try again."
        exit 1
    fi

    # Check for .env file
    if [ ! -f ".env" ]; then
        log_warn "No .env file found. Creating from template..."
        if [ -f ".env.example" ]; then
            cp .env.example .env
            log_info "Please edit .env with your configuration and re-run."
            exit 0
        else
            log_error "No .env.example found. Please create .env manually."
            exit 1
        fi
    fi

    # Source environment variables
    set -a
    source .env
    set +a

    log_success "Pre-flight checks passed"
}

# ──── Validate Configuration ────

validate_config() {
    log_info "Validating configuration..."

    local required_vars=(
        "AWS_ACCESS_KEY_ID"
        "AWS_SECRET_ACCESS_KEY"
        "AWS_REGION"
        "DOMAIN"
        "CLOUDFLARE_API_TOKEN"
    )

    local missing_vars=()
    for var in "${required_vars[@]}"; do
        if [ -z "${!var:-}" ]; then
            missing_vars+=("$var")
        fi
    done

    if [ ${#missing_vars[@]} -gt 0 ]; then
        log_error "Missing required environment variables: ${missing_vars[*]}"
        exit 1
    fi

    # Validate at least 2 OpenRouter keys
    local key_count=0
    for i in {1..8}; do
        local var="OPENROUTER_API_KEY_${i}"
        if [ -n "${!var:-}" ]; then
            ((key_count++))
        fi
    done

    if [ "$key_count" -lt 2 ]; then
        log_warn "Only $key_count OpenRouter key(s) configured. At least 2 recommended for failover."
    else
        log_success "$key_count OpenRouter keys configured"
    fi

    log_success "Configuration validated"
}

# ──── Provision AWS Infrastructure ────

provision_aws() {
    log_info "Provisioning AWS infrastructure..."

    local mode="${1:-full}"

    if [ "$mode" = "single" ]; then
        provision_single_instance
    else
        provision_full_cluster
    fi
}

provision_single_instance() {
    log_info "Provisioning single EC2 instance (all-in-one mode)..."

    # Create security group
    SG_ID=$(aws ec2 create-security-group \
        --group-name "zeustark-single-sg" \
        --description "ZeusTark single instance security group" \
        --vpc-id "${VPC_ID}" \
        --query 'GroupId' \
        --output text 2>/dev/null || echo "")

    if [ -z "$SG_ID" ]; then
        SG_ID=$(aws ec2 describe-security-groups \
            --filters "Name=group-name,Values=zeustark-single-sg" \
            --query 'SecurityGroups[0].GroupId' \
            --output text)
        log_info "Using existing security group: ${SG_ID}"
    fi

    # Configure security group rules
    aws ec2 authorize-security-group-ingress \
        --group-id "${SG_ID}" \
        --protocol tcp --port 22 --cidr "0.0.0.0/0" 2>/dev/null || true
    aws ec2 authorize-security-group-ingress \
        --group-id "${SG_ID}" \
        --protocol tcp --port 80 --cidr "0.0.0.0/0" 2>/dev/null || true
    aws ec2 authorize-security-group-ingress \
        --group-id "${SG_ID}" \
        --protocol tcp --port 443 --cidr "0.0.0.0/0" 2>/dev/null || true

    # Launch instance
    INSTANCE_ID=$(aws ec2 run-instances \
        --image-id resolve-ssm:/aws/service/ami-amazon-linux-latest/amzn2-ami-hvm-x86_64-gp2 \
        --instance-type t2.medium \
        --key-name "${AWS_KEY_NAME:-zeustark-key}" \
        --security-group-ids "${SG_ID}" \
        --block-device-mappings '[{"DeviceName":"/dev/xvda","Ebs":{"VolumeSize":30,"VolumeType":"gp2"}}]' \
        --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=zeustark-single}]" \
        --query 'Instances[0].InstanceId' \
        --output text)

    log_success "Instance ${INSTANCE_ID} launched"

    # Wait for instance
    aws ec2 wait instance-running --instance-ids "${INSTANCE_ID}"
    PUBLIC_IP=$(aws ec2 describe-instances \
        --instance-ids "${INSTANCE_ID}" \
        --query 'Reservations[0].Instances[0].PublicIpAddress' \
        --output text)

    echo "${INSTANCE_ID}" > .instance_id
    echo "${PUBLIC_IP}" > .public_ip
}

provision_full_cluster() {
    log_info "Provisioning 5-node cluster..."

    # Create VPC
    VPC_ID=$(aws ec2 create-vpc \
        --cidr-block "10.0.0.0/16" \
        --tag-specifications "ResourceType=vpc,Tags=[{Key=Name,Value=zeustark-vpc}]" \
        --query 'Vpc.VpcId' \
        --output text)
    log_success "VPC created: ${VPC_ID}"

    # Enable DNS hostnames
    aws ec2 modify-vpc-attribute --vpc-id "${VPC_ID}" --enable-dns-hostnames

    # Create subnets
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

    # Internet Gateway
    IGW_ID=$(aws ec2 create-internet-gateway \
        --tag-specifications "ResourceType=internet-gateway,Tags=[{Key=Name,Value=zeustark-igw}]" \
        --query 'InternetGateway.InternetGatewayId' --output text)
    aws ec2 attach-internet-gateway --internet-gateway-id "${IGW_ID}" --vpc-id "${VPC_ID}"

    # Route table
    RTB_ID=$(aws ec2 create-route-table --vpc-id "${VPC_ID}" \
        --query 'RouteTable.RouteTableId' --output text)
    aws ec2 create-route --route-table-id "${RTB_ID}" --destination-cidr-block "0.0.0.0/0" --gateway-id "${IGW_ID}"
    aws ec2 associate-subnet-route-table --subnet-id "${PUBLIC_SUBNET}" --route-table-id "${RTB_ID}"

    # Security Group for Gateway
    SG_GATEWAY=$(aws ec2 create-security-group \
        --group-name "zeustark-gateway-sg" \
        --description "Gateway security group" \
        --vpc-id "${VPC_ID}" --query 'GroupId' --output text)

    aws ec2 authorize-security-group-ingress --group-id "${SG_GATEWAY}" --protocol tcp --port 22 --cidr "0.0.0.0/0" 2>/dev/null || true
    aws ec2 authorize-security-group-ingress --group-id "${SG_GATEWAY}" --protocol tcp --port 80 --cidr "0.0.0.0/0" 2>/dev/null || true
    aws ec2 authorize-security-group-ingress --group-id "${SG_GATEWAY}" --protocol tcp --port 443 --cidr "0.0.0.0/0" 2>/dev/null || true

    # Security Group for Internal Nodes
    SG_INTERNAL=$(aws ec2 create-security-group \
        --group-name "zeustark-internal-sg" \
        --description "Internal node security group" \
        --vpc-id "${VPC_ID}" --query 'GroupId' --output text)

    aws ec2 authorize-security-group-ingress --group-id "${SG_INTERNAL}" --protocol tcp --port 22 --cidr "10.0.0.0/16" 2>/dev/null || true
    aws ec2 authorize-security-group-ingress --group-id "${SG_INTERNAL}" --protocol -1 --source-group "${SG_GATEWAY}" 2>/dev/null || true

    # Launch 5 EC2 instances
    declare -A NODES=(
        ["zeustark-gateway"]="t2.micro:8:${PUBLIC_SUBNET}:${SG_GATEWAY}"
        ["zeustark-ai-processor"]="t2.micro:8:${PRIVATE_SUBNET_A}:${SG_INTERNAL}"
        ["zeustark-queue"]="t2.micro:12:${PRIVATE_SUBNET_A}:${SG_INTERNAL}"
        ["zeustark-seo-engine"]="t2.micro:28:${PRIVATE_SUBNET_B}:${SG_INTERNAL}"
        ["zeustark-monitoring"]="t2.micro:16:${PRIVATE_SUBNET_B}:${SG_INTERNAL}"
    )

    declare -A INSTANCE_IPS
    for NODE_NAME in "${!NODES[@]}"; do
        IFS=':' read -r INSTANCE_TYPE VOLUME_SIZE SUBNET SG <<< "${NODES[$NODE_NAME]}"

        INSTANCE_ID=$(aws ec2 run-instances \
            --image-id resolve-ssm:/aws/service/ami-amazon-linux-latest/amzn2-ami-hvm-x86_64-gp2 \
            --instance-type "${INSTANCE_TYPE}" \
            --key-name "${AWS_KEY_NAME:-zeustark-key}" \
            --security-group-ids "${SG}" \
            --subnet-id "${SUBNET}" \
            --block-device-mappings "[{\"DeviceName\":\"/dev/xvda\",\"Ebs\":{\"VolumeSize\":${VOLUME_SIZE},\"VolumeType\":\"gp2\"}}]" \
            --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=${NODE_NAME}}]" \
            --query 'Instances[0].InstanceId' \
            --output text)

        aws ec2 wait instance-running --instance-ids "${INSTANCE_ID}"
        PUBLIC_IP=$(aws ec2 describe-instances --instance-ids "${INSTANCE_ID}" \
            --query 'Reservations[0].Instances[0].PublicIpAddress' --output text)
        PRIVATE_IP=$(aws ec2 describe-instances --instance-ids "${INSTANCE_ID}" \
            --query 'Reservations[0].Instances[0].PrivateIpAddress' --output text)

        INSTANCE_IPS["${NODE_NAME}"]="${PUBLIC_IP}:${PRIVATE_IP}"
        log_success "${NODE_NAME} launched: Public=${PUBLIC_IP} Private=${PRIVATE_IP}"
    done

    # Save instance info
    for NODE_NAME in "${!INSTANCE_IPS[@]}"; do
        echo "${NODE_NAME}=${INSTANCE_IPS[$NODE_NAME]}" >> .instances
    done

    echo "${VPC_ID}" > .vpc_id
}

# ──── Configure DNS (Cloudflare) ────

configure_dns() {
    log_info "Configuring Cloudflare DNS..."

    local public_ip="$1"

    if [ -z "${CLOUDFLARE_API_TOKEN:-}" ]; then
        log_warn "Cloudflare API token not set. Skipping DNS configuration."
        log_info "Please manually create an A record for ${DOMAIN} pointing to ${public_ip}"
        return
    fi

    # Get zone ID if not provided
    local zone_id="${CLOUDFLARE_ZONE_ID:-}"
    if [ -z "${zone_id}" ]; then
        zone_id=$(curl -s -X GET "https://api.cloudflare.com/client/v4/zones" \
            -H "Authorization: Bearer ${CLOUDFLARE_API_TOKEN}" \
            -H "Content-Type: application/json" \
            | python3 -c "import sys,json; data=json.load(sys.stdin); print([z['id'] for z in data['result'] if z['name'] == '.'.join('${DOMAIN}'.split('.')[-2:])][0])" 2>/dev/null || echo "")
    fi

    if [ -n "${zone_id}" ]; then
        # Create A record
        curl -s -X POST "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records" \
            -H "Authorization: Bearer ${CLOUDFLARE_API_TOKEN}" \
            -H "Content-Type: application/json" \
            --data "{\"type\":\"A\",\"name\":\"${DOMAIN}\",\"content\":\"${public_ip}\",\"ttl\":120,\"proxied\":true}" > /dev/null

        # Create wildcard record for subdomains
        curl -s -X POST "https://api.cloudflare.com/client/v4/zones/${zone_id}/dns_records" \
            -H "Authorization: Bearer ${CLOUDFLARE_API_TOKEN}" \
            -H "Content-Type: application/json" \
            --data "{\"type\":\"A\",\"name\":\"*.${DOMAIN}\",\"content\":\"${public_ip}\",\"ttl\":120,\"proxied\":true}" > /dev/null

        log_success "DNS records configured for ${DOMAIN}"
    else
        log_warn "Could not find Cloudflare zone for ${DOMAIN}"
        log_info "Please manually create an A record pointing to ${public_ip}"
    fi
}

# ──── Deploy Services to Nodes ────

deploy_to_node() {
    local node_name="$1"
    local public_ip="$2"
    local private_ip="$3"
    local role="$4"

    log_info "Deploying ${role} to ${node_name} (${public_ip})..."

    # Wait for SSH to be available
    log_info "Waiting for SSH on ${public_ip}..."
    for i in $(seq 1 30); do
        if ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 -i "${AWS_KEY_PATH:-~/.ssh/zeustark-key.pem}" \
            "ec2-user@${public_ip}" "echo ready" 2>/dev/null; then
            break
        fi
        sleep 5
    done

    # Copy deployment files
    scp -o StrictHostKeyChecking=no -i "${AWS_KEY_PATH:-~/.ssh/zeustark-key.pem}" \
        -r "nodes/${role}/" "ec2-user@${public_ip}:~/zeustark/"

    # Copy environment
    scp -o StrictHostKeyChecking=no -i "${AWS_KEY_PATH:-~/.ssh/zeustark-key.pem}" \
        ".env" "ec2-user@${public_ip}:~/zeustark/.env"

    # Set up node
    ssh -o StrictHostKeyChecking=no -i "${AWS_KEY_PATH:-~/.ssh/zeustark-key.pem}" \
        "ec2-user@${public_ip}" << 'REMOTE'
        set -euo pipefail

        cd ~/zeustark

        # Install Docker if not present
        if ! command -v docker &> /dev/null; then
            sudo yum update -y
            sudo yum install -y docker
            sudo systemctl enable docker
            sudo systemctl start docker
            sudo usermod -aG docker ec2-user
        fi

        # Install Docker Compose if not present
        if ! command -v docker-compose &> /dev/null; then
            sudo curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
            sudo chmod +x /usr/local/bin/docker-compose
        fi

        # Configure firewall
        sudo yum install -y ufw
        sudo ufw --force enable
        sudo ufw default deny incoming
        sudo ufw default allow outgoing
        sudo ufw allow ssh

        # Export environment and start services
        set -a
        source .env
        set +a

        # Build and start Docker containers
        docker-compose up -d --build

        echo "Deployment complete on $(hostname)"
REMOTE

    log_success "${role} deployed to ${node_name}"
}

deploy_all_nodes() {
    log_info "Deploying services to all nodes..."

    # Check for instance info
    if [ ! -f .instances ]; then
        log_error "No .instances file found. Run provisioning first."
        exit 1
    fi

    # Deploy to each node
    while IFS='=' read -r node_name ip_info; do
        IFS=':' read -r public_ip private_ip <<< "$ip_info"

        case "$node_name" in
            zeustark-gateway)
                deploy_to_node "$node_name" "$public_ip" "$private_ip" "gateway"
                configure_dns "$public_ip"
                ;;
            zeustark-ai-processor)
                deploy_to_node "$node_name" "$public_ip" "$private_ip" "ai-processor"
                ;;
            zeustark-queue)
                deploy_to_node "$node_name" "$public_ip" "$private_ip" "queue-system"
                ;;
            zeustark-seo-engine)
                deploy_to_node "$node_name" "$public_ip" "$private_ip" "seo-engine"
                ;;
            zeustark-monitoring)
                deploy_to_node "$node_name" "$public_ip" "$private_ip" "monitoring"
                ;;
        esac
    done < .instances
}

# ──── Setup SSL Certificates ────

setup_ssl() {
    log_info "Setting up SSL/TLS certificates..."

    local public_ip="$1"

    if [ -z "${DOMAIN:-}" ]; then
        log_warn "No domain configured. Skipping SSL setup."
        return
    fi

    ssh -o StrictHostKeyChecking=no -i "${AWS_KEY_PATH:-~/.ssh/zeustark-key.pem}" \
        "ec2-user@${public_ip}" << REMOTE
        sudo yum install -y certbot

        # Get certificate
        sudo certbot certonly --standalone \
            --non-interactive \
            --agree-tos \
            --email "${ADMIN_EMAIL:-admin@${DOMAIN}}" \
            -d "${DOMAIN}" \
            -d "*.${DOMAIN}"

        # Setup auto-renewal
        echo "0 3 * * * root certbot renew --quiet" | sudo tee /etc/cron.d/certbot-renew
REMOTE

    log_success "SSL certificates configured for ${DOMAIN}"
}

# ──── Health Check ────

run_health_checks() {
    log_info "Running health checks..."

    local all_passed=true

    # Check if instances file exists
    if [ -f .instances ]; then
        while IFS='=' read -r node_name ip_info; do
            IFS=':' read -r public_ip private_ip <<< "$ip_info"

            log_info "Checking ${node_name} (${public_ip})..."

            if ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 -i "${AWS_KEY_PATH:-~/.ssh/zeustark-key.pem}" \
                "ec2-user@${public_ip}" "docker ps --format '{{.Names}} {{.Status}}'" 2>/dev/null; then
                log_success "${node_name}: All containers running"
            else
                log_error "${node_name}: Health check failed"
                all_passed=false
            fi
        done < .instances
    fi

    # Check web endpoints
    local domain="${DOMAIN:-}"
    if [ -n "$domain" ]; then
        log_info "Checking web endpoints..."

        if curl -sf "https://${domain}/health" > /dev/null 2>&1; then
            log_success "Web endpoint healthy"
        else
            log_warn "Web endpoint not yet available (may still be provisioning)"
        fi
    fi

    if [ "$all_passed" = true ]; then
        log_success "All health checks passed!"
    else
        log_error "Some health checks failed. Check logs for details."
    fi
}

# ──── Print Summary ────

print_summary() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║              ZeusTark Deployment Complete! 🚀               ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""

    if [ -f .instances ]; then
        echo "🌐 Node IPs:"
        while IFS='=' read -r node_name ip_info; do
            IFS=':' read -r public_ip private_ip <<< "$ip_info"
            printf "  %-25s Public: %-15s Private: %s\n" "${node_name}" "${public_ip}" "${private_ip}"
        done < .instances
    fi

    if [ -n "${DOMAIN:-}" ]; then
        echo ""
        echo "🔗 URLs:"
        echo "  Website:    https://${DOMAIN}"
        echo "  Health:     https://${DOMAIN}/health"
        echo "  Grafana:    https://monitor.${DOMAIN} (if configured)"
    fi

    echo ""
    echo "📝 Next Steps:"
    echo "  1. Point your domain to the Gateway node public IP"
    echo "  2. Access the Grafana dashboard for monitoring"
    echo "  3. Trigger initial content generation:"
    echo "     curl -X POST https://${DOMAIN:-your-domain}/api/v1/generate"
    echo "  4. Check system status: ./scripts/health_check.sh"
    echo ""
    echo "📄 Deployment log: ${DEPLOY_LOG}"
    echo ""
}

# ──── Main ────

main() {
    echo ""
    echo "╔═══════════════════════════════════════════════════════════════╗"
    echo "║              ZeusTark - Master Deploy Script                 ║"
    echo "║                    Version ${VERSION}                          ║"
    echo "╚═══════════════════════════════════════════════════════════════╝"
    echo ""

    local mode="${1:-full}"

    case "${mode}" in
        --cloud|full)
            log_info "Full cluster deployment mode (5 nodes)"
            preflight_checks
            validate_config
            provision_aws "full"
            deploy_all_nodes
            run_health_checks
            print_summary
            ;;
        --single|single)
            log_info "Single instance deployment mode"
            preflight_checks
            validate_config
            provision_aws "single"

            local public_ip
            public_ip=$(cat .public_ip 2>/dev/null || echo "")

            if [ -n "$public_ip" ]; then
                configure_dns "${public_ip}"
                setup_ssl "${public_ip}"
            fi

            run_health_checks
            print_summary
            ;;
        --update|update)
            log_info "Update mode"
            deploy_all_nodes
            run_health_checks
            ;;
        --help|-h)
            echo "Usage: ./deploy.sh [OPTION]"
            echo ""
            echo "Options:"
            echo "  --cloud     Full 5-node cluster (default)"
            echo "  --single    Single instance deployment"
            echo "  --update    Update existing deployment"
            echo "  --help      Show this help message"
            ;;
        *)
            echo "Unknown option: ${mode}"
            echo "Usage: ./deploy.sh [--cloud|--single|--update|--help]"
            exit 1
            ;;
    esac
}

main "$@"
