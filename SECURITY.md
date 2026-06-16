# Security Policy for ZeusTark

## 🔒 Supported Versions

| Version | Supported          |
| ------- | ------------------ |
| 1.x     | ✅ Active development |

## 🛡️ Security Architecture

ZeusTark implements a defense-in-depth security model across all 5 EC2 nodes.

### Network Security

- **Cloudflare WAF** — DDoS protection, rate limiting, bot management
- **Nginx Reverse Proxy** — Request filtering, IP blacklisting
- **UFW Firewall** — Only necessary ports exposed
- **Fail2Ban** — Brute force protection for SSH and web services

### Authentication

- **SSH Key Authentication Only** — Password login disabled globally
- **API Key Authentication** — All internal services require API keys
- **JWT Tokens** — For user-facing tool endpoints

### Secrets Management

- **No secrets in repository** — All secrets injected via environment variables
- **Startup validation** — System verifies all required secrets before starting
- **GitHub Secrets** — For CI/CD pipeline security
- **Automated key rotation** — OpenRouter keys rotated on schedule

### Application Security

- **Input Validation** — All user inputs sanitized
- **Prompt Injection Protection** — LLM prompt hardening
- **Rate Limiting** — Per-IP, per-endpoint, per-key
- **CSRF Protection** — State-changing operations require tokens
- **Secure Cookies** — HTTPOnly, Secure, SameSite flags
- **CORS Policy** — Strict origin validation

### CI/CD Security

- **Secret Scanning** — GitHub secret scanning enabled
- **Dependency Scanning** — Automated vulnerability checks
- **Container Scanning** — Docker image vulnerability analysis
- **CodeQL Analysis** — Automated code security scanning

## 🚨 Reporting a Vulnerability

**Do not open public issues for security vulnerabilities.**

Instead, send a detailed report to:

📧 **security@zeustark.dev**

### What to Include

- Description of the vulnerability
- Steps to reproduce
- Affected components/versions
- Potential impact
- Suggested fix (if any)

### Response Timeline

- **24 hours** — Acknowledgement of receipt
- **72 hours** — Initial assessment and severity classification
- **7 days** — Fix deployment for critical vulnerabilities
- **30 days** — Complete remediation for moderate vulnerabilities

## 🔐 Security Best Practices for Deployers

1. **Use strong SSH keys** — At least 4096-bit RSA or Ed25519
2. **Enable MFA** — On your AWS and Cloudflare accounts
3. **Rotate keys regularly** — Use `./scripts/rotate_keys.sh`
4. **Monitor logs** — Check `/var/log/zeustark/` regularly
5. **Keep updated** — Run `./deploy.sh --update` weekly
6. **Review access** — Audit IAM users and permissions monthly

## 📋 Security Audit Checklist

- [ ] All secrets stored as environment variables
- [ ] SSH password authentication disabled
- [ ] UFW firewall active on all nodes
- [ ] Fail2Ban configured and running
- [ ] SSL/TLS certificates valid and auto-renewing
- [ ] Cloudflare WAF enabled
- [ ] Rate limiting configured
- [ ] Log rotation enabled
- [ ] Automatic security updates configured
- [ ] Backup strategy verified
- [ ] Monitoring alerts configured
- [ ] Secrets rotation schedule established

## 🔄 Incident Response

1. **Detect** — Monitoring alerts or user report
2. **Assess** — Determine severity and affected systems
3. **Contain** — Isolate affected nodes via security groups
4. **Eradicate** — Remove threat, rotate all keys
5. **Recover** — Restore from clean backup
6. **Review** — Post-mortem analysis and prevention

---

*Last updated: June 2026*
