# ZeusTark Deployment Guide

## 📋 Prerequisites

Before deploying, ensure you have:

### Required Accounts
- **AWS Account** (Free Tier eligible) with IAM admin access
- **GitHub Account** with repository access
- **Cloudflare Account** (Free tier) with domain added
- **OpenRouter Account** with API keys generated

### Required Tools (Local Machine)
- Git
- AWS CLI v2 (`aws --version`)
- Docker & Docker Compose (for local testing)
- SSH client

---

## 🚀 Quick Deploy (One Command)

```bash
# Clone and deploy in one go
git clone https://github.com/<your-username>/zeustark.git
cd zeustark
chmod +x deploy.sh
./deploy.sh
```

The script will:
1. Check all prerequisites
2. Prompt for configuration values
3. Provision AWS infrastructure
4. Configure Cloudflare DNS
5. Deploy Docker containers to all 5 nodes
6. Set up SSL/TLS certificates
7. Configure monitoring
8. Run health checks
9. Print system URLs and credentials

---

## 📝 Manual Configuration

### 1. Environment Variables

Create `.env` file:

```bash
cp .env.example .env
nano .env
```

Required variables:

```bash
# === AWS Configuration ===
AWS_ACCESS_KEY_ID=AKIAIOSFODNN7EXAMPLE
AWS_SECRET_ACCESS_KEY=wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY
AWS_REGION=us-east-1
AWS_KEY_NAME=zeustark-key
AWS_KEY_PATH=~/.ssh/zeustark-key.pem

# === OpenRouter API Keys (minimum 2, up to 8) ===
OPENROUTER_API_KEY_1=sk-or-v1-aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
OPENROUTER_API_KEY_2=sk-or-v1-bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb
OPENROUTER_API_KEY_3=sk-or-v1-cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc
OPENROUTER_API_KEY_4=sk-or-v1-dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd
OPENROUTER_API_KEY_5=sk-or-v1-eeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeeee
OPENROUTER_API_KEY_6=sk-or-v1-ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff
OPENROUTER_API_KEY_7=sk-or-v1-gggggggggggggggggggggggggggggggggggggggggggggggggggggggggg
OPENROUTER_API_KEY_8=sk-or-v1-hhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhhh

# === Domain & Cloudflare ===
DOMAIN=zeustark.example.com
CLOUDFLARE_API_TOKEN=your_cloudflare_api_token
CLOUDFLARE_ZONE_ID=your_zone_id
CLOUDFLARE_EMAIL=your@email.com

# === GitHub (for automated deployments) ===
GH_PAT=github_pat_xxxxxxxxxxxx
GH_REPO=your-username/zeustark

# === Admin Credentials (change these!) ===
ADMIN_EMAIL=admin@zeustark.example.com
ADMIN_PASSWORD=CHANGE_ME_STRONG_PASSWORD_123!

# === Affiliate IDs ===
AMAZON_AFFILIATE_ID=your-tag-20
SHAREASALE_ID=your-shareasale-id
IMPACT_ID=your-impact-id
```

### 2. SSH Key Pair

```bash
ssh-keygen -t ed25519 -f ~/.ssh/zeustark-key -C "zeustark-deploy"
aws ec2 import-key-pair \
  --key-name zeustark-key \
  --public-key-material fileb://~/.ssh/zeustark-key.pub
```

---

## 🏗️ Deployment Options

### Option 1: Full Cloud (5 EC2 Instances) — Recommended

Deploys the complete architecture across 5 t2.micro instances.

```bash
./deploy.sh --cloud
```

**Estimated Time**: 15-20 minutes
**AWS Free Tier Impact**: All 5 instances qualify for free tier

### Option 2: Single Instance (All-in-One)

Deploys everything on one t2.medium or better EC2 instance.

```bash
./deploy.sh --single
```

**Estimated Time**: 8-10 minutes
**Note**: Requires larger instance type (not free tier eligible)

### Option 3: Local Docker (Development)

Runs the entire stack locally for testing and development.

```bash
docker-compose up -d
```

**Access**: http://localhost:8080
**Note**: Limited functionality without OpenRouter keys

### Option 4: Manual Step-by-Step

```bash
# Step 1: Provision infrastructure
./scripts/provision.sh

# Step 2: Configure DNS
./scripts/configure_dns.sh

# Step 3: Deploy services
./scripts/deploy_services.sh

# Step 4: Configure SSL
./scripts/setup_ssl.sh

# Step 5: Verify health
./scripts/health_check.sh
```

---

## 🐳 Docker Deployment

### Build Images

```bash
# Build all images
docker-compose build

# Build specific service
docker-compose build ai-processor

# Build for production
docker-compose -f docker-compose.prod.yml build
```

### Run Services

```bash
# Start all services
docker-compose up -d

# Start specific service
docker-compose up -d gateway

# View logs
docker-compose logs -f

# Scale workers
docker-compose up -d --scale celery-worker=3
```

---

## ☁️ AWS Infrastructure Provisioning

The deploy script uses AWS CLI to create:

### VPC & Networking
```
VPC: 10.0.0.0/16
├── Public Subnet: 10.0.1.0/24
├── Private Subnet A: 10.0.2.0/24
├── Private Subnet B: 10.0.3.0/24
├── Internet Gateway
├── NAT Gateway (for private subnets)
└── Security Groups:
    ├── sg-gateway (ports 80, 443, 22)
    ├── sg-internal (all internal traffic)
    └── sg-monitoring (ports 9090, 3000)
```

### EC2 Instances
```
t2.micro × 5 (Free Tier eligible)
├── zeustark-gateway
├── zeustark-ai-processor
├── zeustark-queue
├── zeustark-seo-engine
└── zeustark-monitoring
```

### EBS Volumes
```
├── Gateway: 8GB gp2 (OS + config)
├── AI Processor: 8GB gp2
├── Queue: 8GB gp2 + 4GB (Redis persistence)
├── SEO Engine: 8GB gp2 + 20GB (generated pages)
└── Monitoring: 8GB gp2 + 8GB (metrics)
```

---

## 🔄 Post-Deployment

### Verify Deployment

```bash
# Run health check
./scripts/health_check.sh

# Check all services
curl https://${DOMAIN}/health
curl https://${DOMAIN}/api/v1/status

# Check monitoring
open http://${MONITORING_IP}:3000
# User: admin
# Password: (generated during setup)
```

### Generate Initial Content

```bash
# Trigger content generation
curl -X POST https://${DOMAIN}/api/v1/generate \
  -H "Authorization: Bearer ${ADMIN_TOKEN}"

# Check queue status
curl https://${DOMAIN}/api/v1/queue/status

# View generated tools
curl https://${DOMAIN}/tools
```

### Setup Backups

```bash
# Configure automated backups
./scripts/setup_backups.sh

# Test backup
./scripts/backup.sh --test

# View backup status
./scripts/backup.sh --status
```

---

## 📊 Monitoring Setup

Grafana dashboards are auto-configured with:

| Dashboard | Description |
|-----------|-------------|
| System Overview | CPU, Memory, Disk across all nodes |
| Traffic Analytics | Request count, latency, error rates |
| Revenue Tracker | Affiliate clicks, ad revenue, conversions |
| OpenRouter Usage | API calls, costs, rate limits, failovers |
| SEO Performance | Indexed pages, crawl stats, rankings |
| Queue Status | Task counts, worker utilization, latency |
| Security Events | Failed logins, blocked IPs, alerts |

---

## 🔧 Maintenance

### Daily Operations

```bash
# Check system status
./scripts/status.sh

# View logs
./scripts/logs.sh --tail 100

# Monitor queue
./scripts/queue_status.sh

# Check backup health
./scripts/backup.sh --verify
```

### Updates

```bash
# Update ZeusTark
git pull origin main
./deploy.sh --update

# Update dependencies
./scripts/update_deps.sh

# Restart specific service
docker-compose restart ai-processor
```

### Troubleshooting

```bash
# Check Docker containers
ssh -i ~/.ssh/zeustark-key.pem ubuntu@<node-ip> "docker ps -a"

# View service logs
ssh -i ~/.ssh/zeustark-key.pem ubuntu@<node-ip> "docker-compose logs -f --tail=100"

# Restart all services
./scripts/restart_all.sh

# Emergency rollback
./scripts/rollback.sh
```

---

## ⚠️ Important Notes

### AWS Free Tier Limits
- **750 hours/month** EC2 (5 t2.micro × 150 hours each OK)
- **30GB EBS** gp2 (free tier: 30GB total)
- **5GB S3** storage
- **ELB** not included (use Cloudflare instead)
- **NAT Gateway** costs ~$0.045/hour — use a public subnet instead

### Cost Optimization
- Use t2.nano (0.5GB RAM) for monitoring node if RAM is tight
- Schedule non-critical nodes to stop during low-traffic hours
- Use Cloudflare caching to reduce origin load
- Compress and rotate logs aggressively

### Security Checklist
- [ ] All passwords changed from defaults
- [ ] SSH password authentication disabled
- [ ] Cloudflare WAF enabled (under Attack mode during setup)
- [ ] Fail2Ban configured
- [ ] SSL certificate valid
- [ ] Security groups restricted
- [ ] Cloudflare proxy enabled (orange cloud)

---

## 🆘 Support

- **Issues**: GitHub Issues
- **Discussions**: GitHub Discussions
- **Documentation**: [zeustark.dev/docs](https://zeustark.dev/docs)

---

*For architecture details, see [ARCHITECTURE.md](ARCHITECTURE.md)*
