# ZeusTark ⚡

**AI-Powered Revenue Platform — Fully Automated, Self-Hosted, Zero Operating Cost**

ZeusTark is a production-ready, fully autonomous AI revenue platform that runs entirely on the **AWS Free Tier**. It combines 100+ AI utility tools, programmatic SEO, affiliate monetization, and micro-SaaS features into a single deployable system.

> **Zero manual work required.** Clone → Configure → Deploy → Earn.

---

## 🚀 Quick Start

```bash
git clone https://github.com/<your-username>/zeustark.git
cd zeustark
chmod +x deploy.sh
./deploy.sh
```

Follow the interactive prompts to configure your AWS credentials, OpenRouter API keys, and domain settings.

---

## 🏗️ Architecture Overview

ZeusTark uses **5 EC2 instances** (t2.micro/nano — AWS Free Tier eligible) organized into specialized nodes:

| Instance | Role | Stack |
|----------|------|-------|
| **Node 1** | Gateway | Nginx, Cloudflare, SSL, WAF, Rate Limiting |
| **Node 2** | AI Processor | OpenRouter orchestration, LLM requests, Key rotation |
| **Node 3** | Queue System | Redis, Celery, Scheduler, Automation workflows |
| **Node 4** | SEO Engine | Page generation, Sitemaps, Structured data, Internal linking |
| **Node 5** | Monitoring | Prometheus, Grafana, Alertmanager, Log aggregation |

![Architecture Diagram](docs/architecture.png)

---

## ✨ Features

### AI Tool Network (100+ Tools)
- AI Title Generator • Meta Description Generator • Product Description Generator
- Email Subject Generator • Blog Outline Generator • YouTube Description Generator
- Hashtag Generator • Keyword Generator • Business Name Generator
- Social Media Caption Generator • And 90+ more...

### 💰 Monetization
- **Affiliate links** automatically embedded in tool outputs
- **Ad placements** optimized for user experience
- **Lead generation** forms with email capture
- **Premium API tier** (future)

### 🔒 Security
- Enterprise-grade security posture
- SSH key authentication only
- Fail2Ban + UFW firewall
- Automatic security updates
- Prompt injection protection
- Rate limiting on all endpoints

### 🤖 Full Automation
- Self-healing infrastructure
- Automatic crash recovery
- Log rotation & backups
- API key rotation
- Auto-scaling content generation
- Scheduled SEO optimization

### 📊 Monitoring
- Real-time traffic dashboard
- Revenue tracking
- OpenRouter usage analytics
- Search indexing status
- System health metrics
- Memory & CPU monitoring

---

## 📋 Prerequisites

- **AWS Account** (Free Tier eligible)
- **GitHub Account** (for source control)
- **Domain Name** (for SSL/TLS)
- **Cloudflare Account** (Free tier — for DNS & DDoS protection)
- **OpenRouter API Keys** (8 free-tier keys recommended)

---

## 🔧 Configuration

All configuration is done through environment variables. Create a `.env` file:

```bash
# AWS Configuration
AWS_ACCESS_KEY_ID=your_access_key
AWS_SECRET_ACCESS_KEY=your_secret_key
AWS_REGION=us-east-1

# OpenRouter (up to 8 keys)
OPENROUTER_API_KEY_1=sk-or-v1-...
OPENROUTER_API_KEY_2=sk-or-v1-...
# ... up to 8 keys

# Domain
DOMAIN=yourdomain.com
CLOUDFLARE_API_TOKEN=your_cloudflare_token

# GitHub (for automated deployments)
GH_PAT=github_pat_...
```

---

## 🐳 Deployment Options

### Option 1: Full Cloud Deployment (Recommended)
```bash
./deploy.sh --cloud
```
Provisions 5 EC2 instances, configures all services, sets up SSL, and starts the platform.

### Option 2: Local Docker Testing
```bash
docker-compose up -d
```
Runs the entire stack locally for development and testing.

### Option 3: Single Instance (Economy)
```bash
./deploy.sh --single
```
Deploys everything on one EC2 instance (limited scale but ₹0 cost).

---

## 📈 Revenue Strategy

ZeusTark generates revenue through multiple channels:

1. **Affiliate Marketing** — Amazon, ShareASale, CJ Affiliate links in tool outputs
2. **Display Advertising** — Carbon Ads, EthicalAds on tool pages
3. **Lead Generation** — Email capture for marketing tool leads
4. **Sponsored Content** — Premium placement in search results
5. **Freemium API** — Paid API access for high-volume users

---

## 🧪 Testing

```bash
# Run all tests
./scripts/test.sh

# Run specific test suite
python -m pytest tests/test_tool_generator.py -v

# Health check
./scripts/health_check.sh
```

---

## 📚 Documentation

- [Architecture Guide](ARCHITECTURE.md)
- [Deployment Guide](DEPLOYMENT.md)
- [Security Policy](SECURITY.md)
- [Contributing Guidelines](CONTRIBUTING.md)

---

## 🛡️ License

MIT License — see [LICENSE](LICENSE) for details.

---

## ⚠️ Disclaimer

This project is for educational purposes. Ensure compliance with:
- AWS Terms of Service
- OpenRouter Terms of Service
- Google Search Guidelines
- Applicable laws and regulations

---

## 🤝 Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines.

---

## 🌟 Star History

If you find this project useful, please give it a ⭐ — it helps others discover it!
