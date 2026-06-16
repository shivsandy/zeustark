# ZeusTark Architecture

## 📐 System Architecture Overview

```
                         ┌─────────────────────────────────────┐
                         │         Cloudflare (DNS + WAF)       │
                         └──────────────┬──────────────────────┘
                                        │
                         ┌──────────────▼──────────────────────┐
                         │         Internet / Users             │
                         └──────────────┬──────────────────────┘
                                        │
                         ┌──────────────▼──────────────────────┐
                         │    Node 1: Gateway (Nginx + SSL)     │
                         │    - Rate Limiting                   │
                         │    - WAF Rules                       │
                         │    - Reverse Proxy                   │
                         └────┬──────────┬──────────┬──────────┘
                              │          │          │
              ┌───────────────┘          │          └───────────────┐
              │                          │                          │
   ┌──────────▼──────────┐  ┌───────────▼──────────┐  ┌──────────▼──────────┐
   │  Node 2: AI Processor │  │  Node 4: SEO Engine  │  │ Node 3: Queue System│
   │                      │  │                      │  │                    │
   │  - OpenRouter API    │  │  - Page Generation   │  │  - Redis Cache     │
   │  - Key Rotation      │  │  - Sitemap Generator │  │  - Celery Workers  │
   │  - Tool Generation   │  │  - Structured Data   │  │  - Task Scheduler  │
   │  - Failover Logic    │  │  - Internal Linking  │  │  - Automation      │
   └──────────┬───────────┘  └───────────┬──────────┘  └──────────┬──────────┘
              │                          │                        │
              └─────────────────────┬────────────────────────────┘
                                    │
                         ┌──────────▼──────────┐
                         │  Node 5: Monitoring  │
                         │                     │
                         │  - Prometheus       │
                         │  - Grafana          │
                         │  - Alertmanager     │
                         │  - Log Aggregation  │
                         └─────────────────────┘
```

## 🔄 Data Flow

### Request Flow (User → Response)

```
User Request
    │
    ▼
Cloudflare (DDoS Protection, Caching)
    │
    ▼
Gateway Node (Nginx - SSL Termination, Rate Limiting)
    │
    ▼
┌─────────────────────────────────────────────────────────┐
│ Request Router                                          │
│                                                         │
│ Tool Page    → AI Processor Node (generate content)     │
│ Static Page  → SEO Engine (serve generated pages)       │
│ API Call     → AI Processor (LLM inference)             │
│ Dashboard    → Monitoring Node (metrics data)           │
└─────────────────────────────────────────────────────────┘
    │
    ▼
Response to User
```

### Content Generation Pipeline

```
Scheduler (Node 3 - Queue System)
    │
    ▼
Content Generation Task Queued (Celery)
    │
    ▼
Worker picks up task
    │
    ▼
┌─────────────────────────────────────────────────────┐
│ AI Processor (Node 2)                               │
│                                                     │
│ 1. Select OpenRouter key (round-robin)              │
│ 2. Check rate limits / health                       │
│ 3. Send prompt to LLM (free model)                  │
│ 4. Process response                                 │
│ 5. Return generated content                         │
└─────────────────────────────────────────────────────┘
    │
    ▼
┌─────────────────────────────────────────────────────┐
│ SEO Engine (Node 4)                                 │
│                                                     │
│ 1. Format as HTML page                              │
│ 2. Add structured data (JSON-LD)                   │
│ 3. Insert affiliate links                           │
│ 4. Add internal links                               │
│ 5. Optimize meta tags                               │
│ 6. Update sitemap                                   │
└─────────────────────────────────────────────────────┘
    │
    ▼
Page published to Gateway Node → Live
```

## 🧩 Component Details

### 1. Gateway Node (Node 1)

**Purpose**: Entry point for all traffic, security enforcement

**Stack**:
- **Nginx**: Reverse proxy, SSL termination, static file serving
- **Cloudflare**: DNS, DDoS protection, edge caching
- **Certbot**: Let's Encrypt SSL auto-renewal
- **Fail2Ban**: Brute force protection
- **UFW**: Firewall management

**Ports Exposed**:
- `80` → Redirect to HTTPS
- `443` → HTTPS traffic
- `22` → SSH (restricted to Cloudflare IPs)

### 2. AI Processing Node (Node 2)

**Purpose**: Handle all AI/LLM operations via OpenRouter

**Components**:
- **OpenRouter Manager**: Key rotation, rate limiting, health checks
- **Tool Generator**: Generates AI tool content using LLM prompts
- **API Gateway**: REST API for tool endpoints
- **Cache Layer**: Redis-based response caching

**Key Features**:
- 8 API key rotation with failover
- Automatic provider switching on rate limits
- Usage analytics and cost tracking
- Prompt injection protection

### 3. Queue System (Node 3)

**Purpose**: Task scheduling, background processing, automation

**Components**:
- **Redis**: Message broker, cache, rate limiter store
- **Celery**: Distributed task queue
- **Scheduler**: Cron-like automation
- **Dashboard**: Flower for task monitoring

**Scheduled Tasks**:
- Generate new tool pages (every 6 hours)
- Update sitemaps (daily)
- Rotate API keys (weekly)
- Backup databases (daily)
- Health checks (every 5 minutes)
- Log rotation (daily)

### 4. SEO Engine (Node 4)

**Purpose**: Generate and optimize SEO content

**Components**:
- **Page Generator**: Creates HTML pages from templates
- **Sitemap Generator**: Maintains XML sitemaps
- **Structured Data**: Adds JSON-LD schemas
- **Internal Linking**: Creates contextual link networks

**SEO Features**:
- Auto-generated landing pages
- Category pages with taxonomy
- Tool pages with unique content
- Breadcrumb structured data
- FAQ schema
- Article schema
- Open Graph tags
- Meta descriptions
- Canonical URLs
- Hreflang tags

### 5. Monitoring Node (Node 5)

**Purpose**: Observability, alerting, system health

**Components**:
- **Prometheus**: Metrics collection and storage
- **Grafana**: Visualization and dashboards
- **Alertmanager**: Alert routing and notifications
- **Loki**: Log aggregation (optional, for resource-constrained setups)

**Dashboards**:
- Traffic Analytics
- Revenue Tracking
- OpenRouter Usage
- Search Indexing Status
- System Health Overview
- Queue Performance
- Error Rates

## 🗄️ Data Storage Strategy

Given AWS Free Tier constraints:

| Data Type | Storage | Notes |
|-----------|---------|-------|
| Generated Pages | EBS Volume (30GB) | On SEO Engine node |
| Redis Cache | In-memory | On Queue System node |
| Prometheus Metrics | EBS Volume (8GB) | On Monitoring node |
| Logs | EBS Volume (rotated) | On all nodes |
| Configuration | Environment variables | Git-injected at deploy |
| Backups | S3 (Free Tier eligible) | 5GB free storage |

## 🐳 Docker Architecture

Each node runs as a Docker Compose stack:

```
node-1-gateway/
  ├── docker-compose.yml
  ├── nginx/
  ├── certbot/
  └── fail2ban/

node-2-ai-processor/
  ├── docker-compose.yml  
  ├── openrouter/
  └── tool-generator/

node-3-queue/
  ├── docker-compose.yml
  ├── redis/
  ├── celery/
  └── scheduler/

node-4-seo/
  ├── docker-compose.yml
  ├── page-generator/
  └── sitemap-generator/

node-5-monitoring/
  ├── docker-compose.yml
  ├── prometheus/
  ├── grafana/
  └── alertmanager/
```

## 🔗 Inter-Node Communication

- **Internal API** — HTTP REST over private subnet (VPC)
- **Redis** — Shared cache across AI Processor and SEO Engine
- **Celery** — Distributed task queue across all workers
- **Prometheus** — Metrics scraping from all nodes

## 🌐 Network Topology

```
VPC: 10.0.0.0/16
├── Public Subnet A (10.0.1.0/24)
│   ├── Gateway Node (10.0.1.10)
│   └── NAT Gateway
├── Private Subnet B (10.0.2.0/24)
│   ├── AI Processor (10.0.2.10)
│   ├── Queue System (10.0.2.20)
│   └── SEO Engine (10.0.2.30)
└── Private Subnet C (10.0.3.0/24)
    └── Monitoring Node (10.0.3.10)
```

## 📈 Scalability Considerations

While designed for AWS Free Tier (minimal resources), ZeusTark can scale:

- **Horizontally**: Add more AI Processor nodes behind the Gateway
- **Vertically**: Upgrade EC2 instance types
- **Service Separation**: Split into microservices
- **Database**: Add PostgreSQL for persistent storage
- **CDN**: Cloudflare for edge caching

## 🔐 Security Architecture

See [SECURITY.md](SECURITY.md) for detailed security architecture.

**Key principles**:
- Defense in depth
- Least privilege access
- Network segmentation
- Secrets never in repository
- Encryption in transit (TLS 1.3)
- Automated security scanning

---

*For deployment instructions, see [DEPLOYMENT.md](DEPLOYMENT.md)*
