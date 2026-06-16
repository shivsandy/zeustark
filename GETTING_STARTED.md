# 🚀 ZeusTark - Getting Started Guide

## Complete Walkthrough: From Zero to Deployed Platform

This guide walks you through **everything** needed to get ZeusTark up and running — including where to create accounts, what you need to sign up for, and the exact order to do things.

---

## 📋 What You'll Need

| # | What | Cost | Time Needed |
|---|------|------|-------------|
| 1 | **GitHub Account** | Free | 5 min |
| 2 | **AWS Account** | Free Tier | 15 min |
| 3 | **Domain Name** | $8-12/year | 10 min |
| 4 | **Cloudflare Account** | Free | 5 min |
| 5 | **OpenRouter Account** | Free credits | 10 min |
| 6 | **SSH Client** | Free (built-in) | Already have |

---

## 🔷 Step 1: Create a GitHub Account (if you don't have one)

**What it's for:** Storing the ZeusTark code, running CI/CD pipelines, and deploying.

**Signup:**
1. Go to **[github.com/signup](https://github.com/signup)**
2. Enter your email, create a password, pick a username
3. Verify your email address
4. Choose **"Free"** plan when prompted

**What to do next:**
- Later you'll fork or clone the ZeusTark repo to your account

---

## 🔷 Step 2: Create an AWS Account

**What it's for:** Hosting the 5 EC2 instances that run ZeusTark.

**Signup:**
1. Go to **[aws.amazon.com/free](https://aws.amazon.com/free)**
2. Click **"Create a Free Account"**
3. Enter email and AWS account name
4. Set a master password (save this somewhere!)
5. Choose **"Personal"** account type
6. Enter your billing information (credit card required, but Free Tier is free)
7. Verify your phone number (AWS calls you with a code)
8. Choose the **Free Support Plan**

> ⚠️ **Important:** AWS Free Tier includes 750 hours/month of t2.micro instances. With 5 instances running 24/7, you use 5 × 24 × 30 = 3,600 hours/month. You get 750 free hours/month across ALL instances. That means you get **~150 hours free per instance** (about 6 days per month per instance). After that, costs are ~$0.0116/hour per instance ($8.35/month per instance, ~$42/month for all 5). You can stop instances when not in use to stay within free tier.

**What you need to create inside AWS:**

### 2a: Create an IAM User (for programmatic access)

1. Go to **[AWS IAM Console](https://console.aws.amazon.com/iam/)**
2. Click **"Users"** → **"Create user"**
3. Name: `zeustark-deployer`
4. Check **"Provide user access to the AWS Management Console"** → *Unchecked* (we want API access only)
5. Check **"Access key - Programmatic access"**
6. Click **"Next"**
7. Select **"Attach policies directly"**
8. Search and check: `AmazonEC2FullAccess`
9. Click **"Next"** → **"Create user"**
10. **IMPORTANT:** Copy the **Access Key ID** and **Secret Access Key** and save them somewhere safe. You'll never see the secret key again.

### 2b: Create an SSH Key Pair

You can do this in two ways:

**Option A: Create in AWS Console**
1. Go to **[EC2 Key Pairs](https://console.aws.amazon.com/ec2/v2/home?#KeyPairs:)**
2. Click **"Create key pair"**
3. Name: `zeustark-key`
4. Type: `ED25519` (more secure, faster)
5. Format: `.pem` for macOS/Linux, `.ppk` for PuTTY (Windows)
6. Click **"Create"** — the file downloads automatically
7. Save it to `~/.ssh/zeustark-key.pem` (macOS/Linux) or a safe folder (Windows)

**Option B: Create locally (recommended)**
```bash
# Generate SSH key
ssh-keygen -t ed25519 -f ~/.ssh/zeustark-key -C "zeustark"

# Import to AWS
aws ec2 import-key-pair \
  --key-name zeustark-key \
  --public-key-material fileb://~/.ssh/zeustark-key.pub

# Create PEM format for SSH
cp ~/.ssh/zeustark-key ~/.ssh/zeustark-key.pem
chmod 400 ~/.ssh/zeustark-key.pem
```

---

## 🔷 Step 3: Buy a Domain Name

**What it's for:** SSL certificates, public access to your tools, professional appearance.

**Where to buy ($8-12/year):**
| Registrar | Price | Notes |
|-----------|-------|-------|
| **[Cloudflare Registrar](https://www.cloudflare.com/products/registrar/)** | Cost price | Best option — no markup, includes DNS |
| **[Namecheap](https://www.namecheap.com/)** | $8-12 | Good alternative |
| **[Google Domains](https://domains.google/)** | $12 | Easy to use |
| **[GoDaddy](https://www.godaddy.com/)** | $10-15 | Widely known |

**Recommendation:** Use **Cloudflare Registrar** + **Cloudflare DNS** (free) for the best experience. You get the domain at cost + free DDoS protection + free CDN.

**What to buy:**
- Pick any name (e.g., `aipower.tools`, `smartgenie.io`, `contentcraft.dev`)
- Keep it short and memorable
- Try to include keywords about what the platform does

---

## 🔷 Step 4: Create a Cloudflare Account

**What it's for:** DNS management (pointing your domain), DDoS protection, CDN caching, WAF (web application firewall), SSL management.

**Signup:**
1. Go to **[dash.cloudflare.com/sign-up](https://dash.cloudflare.com/sign-up)**
2. Enter your email and create a password
3. Click **"Create Account"**

**Adding your domain:**
1. Click **"Add a Site"**
2. Enter your domain name (e.g., `yourdomain.com`)
3. Choose the **"Free"** plan
4. Cloudflare will scan your current DNS records
5. Review and click **"Continue"**
6. Cloudflare gives you **two nameserver addresses** (e.g., `ns1.cloudflare.com`, `ns2.cloudflare.com`)
7. Go to your domain registrar and update the nameservers to these
8. Wait 5-30 minutes for the change to propagate

**Get your API Token (for automated DNS):**
1. In Cloudflare dashboard, go to **[API Tokens](https://dash.cloudflare.com/profile/api-tokens)**
2. Click **"Create Token"**
3. Click **"Use template"** next to **"Edit zone DNS"**
4. Under **"Zone Resources"**, select your domain
5. Click **"Continue to summary"** → **"Create Token"**
6. **Copy the token** and save it — you'll need this for `CLOUDFLARE_API_TOKEN`

**Get your Zone ID:**
1. In Cloudflare dashboard, click on your domain
2. Scroll down — the **Zone ID** is on the right side under **"API"**
3. Copy it for `CLOUDFLARE_ZONE_ID`

---

## 🔷 Step 5: Create an OpenRouter Account

**What it's for:** Access to free AI models (LLMs) for generating tool content. OpenRouter provides a unified API to many models.

**Signup:**
1. Go to **[openrouter.ai/auth](https://openrouter.ai/auth)**
2. Click **"Sign up"** using Google, GitHub, or email
3. Verify your email

**Get your API Keys:**
1. Go to **[openrouter.ai/keys](https://openrouter.ai/keys)**
2. Click **"Create Key"**
3. Give it a name like `zeustark-key-1`
4. Choose the key type — for free models, just click **"Create"**
5. **Copy the key** (starts with `sk-or-v1-...`) and save it
6. Repeat steps 2-5 to create **at least 2 keys** (ZeusTark needs minimum 2 for failover, up to 8 recommended)

> 💡 **Free Models Available:**
> - `google/gemini-2.0-flash-free:free` — Fast, great for most tasks (recommended primary)
> - `meta-llama/llama-3.2-3b-instruct:free` — Good fallback (recommended fallback)
> - `mistralai/mistral-7b-instruct:free` — Alternative fallback
> - `microsoft/phi-3-mini-4k-instruct:free` — Lightweight option
>
> These models are **completely free** — no credit card needed. Rate limits apply but are generous.

**Add credits (optional, for paid models):**
1. Go to **[openrouter.ai/credits](https://openrouter.ai/credits)**
2. You get **$1 free credit** on signup
3. Add more if you want access to GPT-4 or Claude

---

## 🔷 Step 6: Sign Up for Affiliate Programs (Optional, for Revenue)

These let you earn money from your ZeusTark platform. Set up after deployment.

| Program | Sign Up | What You'll Earn | Payout |
|---------|---------|------------------|--------|
| **[Amazon Associates](https://affiliate-program.amazon.com/)** | amazon.com/associates | 1-10% commission | Gift card or bank |
| **[ShareASale](https://www.shareasale.com/)** | shareasale.com | Varies by merchant | Check/ACH |
| **[Impact](https://impact.com/)** | impact.com | Varies by merchant | Varies |
| **[Rakuten Advertising](https://rakutenadvertising.com/)** | rakutenadvertising.com | Varies | Varies |

Each program will give you an **affiliate ID/tag** that you'll put in your `.env` file.

---

## 🔷 Step 7: Install Required Tools on Your Computer

You need these installed **before** you can deploy.

### macOS
```bash
# Install Homebrew (if not installed)
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Install required tools
brew install git awscli
```

### Windows (using Git Bash or WSL)
```bash
# Download and install:
# 1. Git: https://git-scm.com/download/win
# 2. AWS CLI: https://aws.amazon.com/cli/
```

### Linux (Ubuntu/Debian)
```bash
sudo apt update && sudo apt install -y git curl wget
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip
sudo ./aws/install
```

### Verify Installation
```bash
git --version      # Should show git 2.x+
aws --version      # Should show aws-cli/2.x+
ssh -V             # Should show OpenSSH
```

### Configure AWS CLI
```bash
aws configure
# AWS Access Key ID: [paste from Step 2a]
# AWS Secret Access Key: [paste from Step 2a]
# Default region: us-east-1
# Default output format: json
```

---

## 🔷 Step 8: Clone ZeusTark & Configure

```bash
# Clone the repository
git clone https://github.com/<YOUR_USERNAME>/zeustark.git
cd zeustark

# Make all scripts executable
chmod +x deploy.sh scripts/setup.sh instance*.sh stop*.sh start*.sh

# Create your environment file
cp .env.example .env
```

Now edit `.env` with all the values you collected:

```bash
nano .env   # or use VS Code / notepad
```

Fill in these values:
```
AWS_ACCESS_KEY_ID = [from Step 2a]
AWS_SECRET_ACCESS_KEY = [from Step 2a]
AWS_REGION = us-east-1
AWS_KEY_NAME = zeustark-key
AWS_KEY_PATH = ~/.ssh/zeustark-key.pem

OPENROUTER_API_KEY_1 = sk-or-v1-... [from Step 5]
OPENROUTER_API_KEY_2 = sk-or-v1-... [from Step 5]
OPENROUTER_API_KEY_3 = sk-or-v1-... [optional]
OPENROUTER_API_KEY_4 = sk-or-v1-... [optional]
OPENROUTER_API_KEY_5 = sk-or-v1-... [optional]
OPENROUTER_API_KEY_6 = sk-or-v1-... [optional]
OPENROUTER_API_KEY_7 = sk-or-v1-... [optional]
OPENROUTER_API_KEY_8 = sk-or-v1-... [optional]

DOMAIN = yourdomain.com [from Step 3]
CLOUDFLARE_API_TOKEN = [from Step 4]
CLOUDFLARE_ZONE_ID = [from Step 4]
CLOUDFLARE_EMAIL = your@email.com

AMAZON_AFFILIATE_ID = your-tag-20 [optional, from Step 6]
SHAREASALE_ID = your-id [optional, from Step 6]

ADMIN_EMAIL = admin@yourdomain.com
ADMIN_PASSWORD = CHANGE_THIS_TO_STRONG_PASSWORD

REDIS_PASSWORD = CHANGE_THIS_TO_STRONG_PASSWORD
GRAFANA_ADMIN_PASSWORD = CHANGE_THIS_TO_STRONG_PASSWORD
```

> ⚠️ **CRITICAL:** Never commit `.env` to Git. It's in `.gitignore` already, but double-check you don't accidentally `git add .env`.

---

## 🔷 Step 9: Choose Your Deployment Path

You have **two options**:

### 🅰️ Option A: Interactive Setup (Recommended for first time)

```bash
./scripts/setup.sh
```

This interactive script will:
1. 🟢 Ask you for each value with helpful prompts
2. 🔑 Auto-generate SSH keys if needed
3. ✅ Verify your AWS credentials work
4. 🌐 Provision VPC, subnets, security groups, and 5 EC2 instances
5. 📝 Write your `.env` file
6. 🎯 Print a summary with all IPs and URLs

### 🅱️ Option B: Quick Deploy (if you already configured .env)

```bash
# Deploy all 5 nodes
./deploy.sh --cloud

# Or deploy on a single instance (economy mode)
./deploy.sh --single
```

---

## 🔷 Step 10: Post-Deployment Checklist

After the deployment completes, do these steps in order:

### ✅ 1. Configure DNS
```bash
# If you set up Cloudflare, run:
./update-dns.sh

# OR manually: Create an A record pointing your domain to the Gateway's public IP
# Gateway IP is shown in the setup summary
```

### ✅ 2. Verify All Nodes Are Running
```bash
./scripts/health_check.sh
```

### ✅ 3. Access Your Platform
```
Website:    https://yourdomain.com
Health:     https://yourdomain.com/health
API Tools:  https://yourdomain.com/api/v1/tools
Grafana:    http://<monitoring-ip>:3000    (admin:your-grafana-password)
Flower:     http://<queue-ip>:5555         (admin:your-admin-password)
```

### ✅ 4. Generate Initial Content
```bash
curl -X POST https://yourdomain.com/api/v1/generate/all \
  -H "Authorization: Bearer YOUR_ADMIN_PASSWORD"
```

This generates all 100+ AI tool pages. It takes 5-10 minutes.

### ✅ 5. View Your AI Tools
```
https://yourdomain.com/tools/ai-title-generator/
https://yourdomain.com/tools/ai-meta-description-generator/
https://yourdomain.com/tools/ai-keyword-generator/
https://yourdomain.com/tools/ai-business-name-generator/
... and 96 more!
```

### ✅ 6. Set Up Affiliate Links (Optional)
Edit your `.env` with your affiliate IDs from Step 6, then redeploy:
```bash
./deploy.sh --update
```

---

## 🔷 Starting & Stopping Instances

### To stop everything (when not in use to save AWS costs):
```bash
# SSH into each instance and run:
./stop1.sh   # On Gateway
./stop2.sh   # On AI Processor  
./stop3.sh   # On Queue System
./stop4.sh   # On SEO Engine
./stop5.sh   # On Monitoring
```

### To start everything again:
```bash
# SSH into each instance and run:
./start1.sh   # On Gateway
./start2.sh   # On AI Processor
./start3.sh   # On Queue System
./start4.sh   # On SEO Engine
./start5.sh   # On Monitoring
```

---

## 🔷 Quick Reference: All Signup Links

| Service | Signup URL | What You Get |
|---------|-----------|--------------|
| **GitHub** | [github.com/signup](https://github.com/signup) | Source control, CI/CD |
| **AWS Free Tier** | [aws.amazon.com/free](https://aws.amazon.com/free) | 5 EC2 instances |
| **Cloudflare Free** | [dash.cloudflare.com/sign-up](https://dash.cloudflare.com/sign-up) | DNS, DDoS, WAF, CDN |
| **OpenRouter** | [openrouter.ai/auth](https://openrouter.ai/auth) | Free AI models |
| **Namecheap** | [namecheap.com](https://www.namecheap.com/) | Domain names (~$8/yr) |
| **Amazon Associates** | [affiliate-program.amazon.com](https://affiliate-program.amazon.com/) | Affiliate revenue |
| **ShareASale** | [shareasale.com](https://www.shareasale.com/) | Affiliate revenue |

---

## 🔷 Estimated Timeline

| Phase | What You're Doing | Time |
|-------|-------------------|------|
| **Phase 1** | Create accounts (GitHub, AWS, Cloudflare, OpenRouter, Domain) | 30-45 min |
| **Phase 2** | Install tools (Git, AWS CLI) + configure | 10-15 min |
| **Phase 3** | Clone repo + set up `.env` | 10 min |
| **Phase 4** | Run setup script → provisions 5 instances | 10-15 min |
| **Phase 5** | Deploy services with deploy.sh | 10-15 min |
| **Phase 6** | Configure DNS + verify health | 10 min |
| **Phase 7** | Generate content + verify tools work | 10 min |
| **Total** | **Everything** | **~1-2 hours** |

---

## 🔷 Troubleshooting

| Problem | Likely Cause | Solution |
|---------|-------------|----------|
| "Permission denied" when SSH-ing | Wrong key or permissions | `chmod 400 ~/.ssh/zeustark-key.pem` |
| AWS CLI "Unable to locate credentials" | AWS not configured | Run `aws configure` again |
| Nginx 502 Bad Gateway | AI Processor not running | SSH into instance2, run `./start2.sh` |
| "No module named..." | Python deps not installed | Run `pip install -r requirements.txt` |
| DNS not resolving | Nameservers not updated | Check Cloudflare → check registrar nameservers |
| SSL certificate invalid | Let's Encrypt not set up | Run `sudo certbot --nginx -d yourdomain.com` |
| OpenRouter "401 Unauthorized" | Bad API key | Check OPENROUTER_API_KEY_1 in `.env` |

---

## 🔷 Where to Go From Here

- **[DEPLOYMENT.md](DEPLOYMENT.md)** — Detailed deployment instructions
- **[ARCHITECTURE.md](ARCHITECTURE.md)** — How the system works internally
- **[SECURITY.md](SECURITY.md)** — Security best practices
- **[README.md](README.md)** — Project overview

---

*Your ZeusTark platform is now live! 🚀 Start sharing your AI tools and watch the traffic grow.*
