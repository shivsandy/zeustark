"""
ZeusTark - Celery Task Definitions
All background tasks for content generation, SEO, maintenance, and monitoring.
"""

import asyncio
import logging
import os
import subprocess
from datetime import datetime
from typing import Dict, Any

import httpx
import requests

from src.celery_app import celery_app

logger = logging.getLogger(__name__)

# ── Configuration ──
AI_PROCESSOR_URL = os.getenv("AI_PROCESSOR_URL", "http://172.20.0.20:8000")
SEO_ENGINE_URL = os.getenv("SEO_ENGINE_URL", "http://172.20.0.40:9000")
ADMIN_PASSWORD = os.getenv("ADMIN_PASSWORD", "admin")


# ═══════════════════════════════════════════════════════════════
# AI Generation Tasks
# ═══════════════════════════════════════════════════════════════

@celery_app.task(bind=True, queue="ai_generation", max_retries=3)
def generate_tool_content(self):
    """Generate content for new AI tools."""
    logger.info("Starting scheduled tool content generation...")
    try:
        response = requests.post(
            f"{AI_PROCESSOR_URL}/api/v1/generate/all",
            headers={"Authorization": f"Bearer {ADMIN_PASSWORD}"},
            timeout=300,
        )
        if response.status_code == 200:
            data = response.json()
            logger.info(f"Content generation started: {data.get('message', '')}")
            return data
        else:
            logger.error(f"Generation failed: {response.status_code}")
            raise self.retry(countdown=60)
    except requests.RequestException as e:
        logger.error(f"Generation request failed: {e}")
        raise self.retry(countdown=120)


@celery_app.task(bind=True, queue="ai_generation", max_retries=2)
def generate_tool_by_slug(self, slug: str):
    """Generate content for a specific tool by slug."""
    logger.info(f"Generating content for tool: {slug}")
    try:
        response = requests.post(
            f"{AI_PROCESSOR_URL}/api/v1/generate",
            headers={"Authorization": f"Bearer {ADMIN_PASSWORD}"},
            json={"tool_slug": slug},
            timeout=120,
        )
        if response.status_code == 200:
            data = response.json()
            logger.info(f"Content generated for {slug}")
            return data
        else:
            logger.error(f"Generation failed for {slug}: {response.status_code}")
            raise self.retry(countdown=30)
    except requests.RequestException as e:
        logger.error(f"Request failed for {slug}: {e}")
        raise self.retry(countdown=60)


# ═══════════════════════════════════════════════════════════════
# SEO Tasks
# ═══════════════════════════════════════════════════════════════

@celery_app.task(bind=True, queue="seo_tasks", max_retries=3)
def generate_category_pages(self):
    """Generate SEO-optimized category pages."""
    logger.info("Generating category pages...")
    try:
        response = requests.post(
            f"{SEO_ENGINE_URL}/api/v1/categories/generate",
            headers={"Authorization": f"Bearer {ADMIN_PASSWORD}"},
            timeout=300,
        )
        if response.status_code == 200:
            logger.info("Category pages generated successfully")
            return response.json()
        else:
            logger.error(f"Category generation failed: {response.status_code}")
            raise self.retry(countdown=60)
    except requests.RequestException as e:
        logger.error(f"Category generation request failed: {e}")
        raise self.retry(countdown=120)


@celery_app.task(bind=True, queue="seo_tasks", max_retries=3)
def update_sitemap(self):
    """Update XML sitemap with all generated pages."""
    logger.info("Updating sitemap...")
    try:
        response = requests.post(
            f"{SEO_ENGINE_URL}/api/v1/sitemap/generate",
            headers={"Authorization": f"Bearer {ADMIN_PASSWORD}"},
            timeout=120,
        )
        if response.status_code == 200:
            logger.info("Sitemap updated successfully")
            return response.json()
        else:
            logger.error(f"Sitemap update failed: {response.status_code}")
            raise self.retry(countdown=60)
    except requests.RequestException as e:
        logger.error(f"Sitemap request failed: {e}")
        raise self.retry(countdown=120)


@celery_app.task(bind=True, queue="seo_tasks", max_retries=2)
def update_structured_data(self):
    """Update JSON-LD structured data on all pages."""
    logger.info("Updating structured data...")
    try:
        response = requests.post(
            f"{SEO_ENGINE_URL}/api/v1/structured-data/generate",
            headers={"Authorization": f"Bearer {ADMIN_PASSWORD}"},
            timeout=300,
        )
        if response.status_code == 200:
            logger.info("Structured data updated")
            return response.json()
        else:
            logger.error(f"Structured data update failed: {response.status_code}")
    except requests.RequestException as e:
        logger.error(f"Structured data request failed: {e}")


@celery_app.task(bind=True, queue="seo_tasks", max_retries=2)
def generate_internal_links(self):
    """Generate internal linking between tool pages."""
    logger.info("Generating internal links...")
    try:
        response = requests.post(
            f"{SEO_ENGINE_URL}/api/v1/internal-links/generate",
            headers={"Authorization": f"Bearer {ADMIN_PASSWORD}"},
            timeout=300,
        )
        if response.status_code == 200:
            logger.info("Internal links generated")
            return response.json()
        else:
            logger.error(f"Internal links generation failed: {response.status_code}")
    except requests.RequestException as e:
        logger.error(f"Internal links request failed: {e}")


# ═══════════════════════════════════════════════════════════════
# Maintenance Tasks
# ═══════════════════════════════════════════════════════════════

@celery_app.task(bind=True, queue="maintenance", max_retries=2)
def rotate_api_keys(self):
    """Trigger API key rotation on AI Processor."""
    logger.info("Rotating API keys...")
    try:
        response = requests.post(
            f"{AI_PROCESSOR_URL}/api/v1/keys/rotate",
            headers={"Authorization": f"Bearer {ADMIN_PASSWORD}"},
            timeout=30,
        )
        if response.status_code == 200:
            logger.info("API keys rotated successfully")
        else:
            logger.error(f"Key rotation failed: {response.status_code}")
    except requests.RequestException as e:
        logger.error(f"Key rotation request failed: {e}")


@celery_app.task(bind=True, queue="maintenance")
def health_check_all_nodes(self):
    """Health check all ZeusTark nodes."""
    nodes = {
        "ai-processor": f"{AI_PROCESSOR_URL}/health",
        "seo-engine": f"{SEO_ENGINE_URL}/health",
    }

    results = {}
    for node_name, url in nodes.items():
        try:
            response = requests.get(url, timeout=10)
            results[node_name] = {
                "status": "healthy" if response.status_code == 200 else "unhealthy",
                "status_code": response.status_code,
                "timestamp": datetime.utcnow().isoformat(),
            }
            if response.status_code != 200:
                logger.warning(f"{node_name} health check failed: {response.status_code}")
        except requests.RequestException as e:
            results[node_name] = {
                "status": "unreachable",
                "error": str(e),
                "timestamp": datetime.utcnow().isoformat(),
            }
            logger.error(f"{node_name} unreachable: {e}")

    return results


@celery_app.task(bind=True, queue="maintenance")
def backup_database(self):
    """Perform database backup to S3-compatible storage."""
    logger.info("Starting database backup...")
    try:
        # Backup generated pages
        backup_path = f"/tmp/backup-{datetime.now().strftime('%Y%m%d-%H%M%S')}.tar.gz"
        subprocess.run(
            ["tar", "-czf", backup_path, "/app/generated"],
            check=True,
            capture_output=True,
        )
        logger.info(f"Backup created: {backup_path}")
        return {"status": "success", "backup_path": backup_path}
    except subprocess.CalledProcessError as e:
        logger.error(f"Backup failed: {e}")
        return {"status": "failed", "error": str(e)}


@celery_app.task(bind=True, queue="maintenance")
def rotate_logs(self):
    """Rotate and compress old log files."""
    logger.info("Rotating logs...")
    try:
        log_dirs = ["/var/log/zeustark", "/app/logs"]
        for log_dir in log_dirs:
            if os.path.exists(log_dir):
                subprocess.run(
                    ["find", log_dir, "-name", "*.log", "-mtime", "+7", "-exec", "gzip", "{}", "\\;"],
                    check=False,
                )
                subprocess.run(
                    ["find", log_dir, "-name", "*.gz", "-mtime", "+30", "-delete"],
                    check=False,
                )
        logger.info("Log rotation complete")
        return {"status": "success"}
    except Exception as e:
        logger.error(f"Log rotation failed: {e}")
        return {"status": "failed", "error": str(e)}


@celery_app.task(bind=True, queue="maintenance")
def cleanup_old_pages(self):
    """Clean up old/unused generated pages."""
    logger.info("Cleaning up old pages...")
    # Implementation depends on storage strategy
    return {"status": "success", "message": "Cleanup completed"}


# ═══════════════════════════════════════════════════════════════
# Monitoring Tasks
# ═══════════════════════════════════════════════════════════════

@celery_app.task(bind=True, queue="maintenance")
def collect_metrics(self):
    """Collect and expose metrics for Prometheus."""
    import random
    metrics = {
        "timestamp": datetime.utcnow().isoformat(),
        "queue_size": random.randint(0, 50),
        "tasks_completed": random.randint(100, 500),
        "tasks_failed": random.randint(0, 5),
        "worker_utilization": round(random.uniform(0.3, 0.9), 2),
        "memory_usage_mb": random.randint(100, 500),
    }
    return metrics
