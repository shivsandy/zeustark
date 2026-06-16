"""
ZeusTark - Celery Application Configuration
Distributed task queue for background processing and automation.
"""

import os
import logging
from datetime import timedelta

from celery import Celery
from celery.schedules import crontab
from kombu import Queue, Exchange

logger = logging.getLogger(__name__)

# ── Redis Configuration ──
REDIS_PASSWORD = os.getenv("REDIS_PASSWORD", "redis123")
REDIS_HOST = os.getenv("REDIS_HOST", "172.20.0.31")
REDIS_PORT = int(os.getenv("REDIS_PORT", "6379"))

BROKER_URL = f"redis://:{REDIS_PASSWORD}@{REDIS_HOST}:{REDIS_PORT}/0"
RESULT_BACKEND = f"redis://:{REDIS_PASSWORD}@{REDIS_HOST}:{REDIS_PORT}/1"

# ── Create Celery App ──
celery_app = Celery(
    "zeustark",
    broker=BROKER_URL,
    backend=RESULT_BACKEND,
    include=[
        "src.tasks",
        "src.scheduler",
    ],
)

# ── Celery Configuration ──
celery_app.conf.update(
    # Task settings
    task_serializer="json",
    accept_content=["json"],
    result_serializer="json",
    timezone="UTC",
    enable_utc=True,
    # Task result settings
    task_track_started=True,
    task_store_errors_even_if_ignored=True,
    # Rate limiting
    task_acks_late=True,
    task_reject_on_worker_lost=True,
    task_acks_on_failure_or_timeout=False,
    task_default_rate_limit="10/m",
    # Queue configuration
    task_queues=[
        Queue(
            "default",
            Exchange("default", type="direct"),
            routing_key="default",
        ),
        Queue(
            "ai_generation",
            Exchange("ai_generation", type="direct"),
            routing_key="ai_generation",
        ),
        Queue(
            "seo_tasks",
            Exchange("seo_tasks", type="direct"),
            routing_key="seo_tasks",
        ),
        Queue(
            "maintenance",
            Exchange("maintenance", type="direct"),
            routing_key="maintenance",
        ),
    ],
    task_default_queue="default",
    task_default_exchange="default",
    task_default_routing_key="default",
    # Worker settings
    worker_max_tasks_per_child=100,
    worker_max_memory_per_child=120000,  # 120MB
    worker_send_task_events=True,
    task_send_sent_event=True,
    # Result expiration (7 days)
    result_expires=timedelta(days=7),
)

# ── Beat Schedule (Periodic Tasks) ──
celery_app.conf.beat_schedule = {
    # Content Generation
    "generate-tool-content": {
        "task": "src.tasks.generate_tool_content",
        "schedule": crontab(hour="*/6", minute="0"),  # Every 6 hours
        "options": {"queue": "ai_generation"},
    },
    "generate-category-pages": {
        "task": "src.tasks.generate_category_pages",
        "schedule": crontab(hour="*/12", minute="30"),  # Every 12 hours
        "options": {"queue": "seo_tasks"},
    },
    # SEO Tasks
    "update-sitemap": {
        "task": "src.tasks.update_sitemap",
        "schedule": crontab(hour="*/4", minute="15"),  # Every 4 hours
        "options": {"queue": "seo_tasks"},
    },
    "update-structured-data": {
        "task": "src.tasks.update_structured_data",
        "schedule": crontab(hour="*/8", minute="45"),  # Every 8 hours
        "options": {"queue": "seo_tasks"},
    },
    "generate-internal-links": {
        "task": "src.tasks.generate_internal_links",
        "schedule": crontab(hour="*/12", minute="0"),  # Every 12 hours
        "options": {"queue": "seo_tasks"},
    },
    # Maintenance Tasks
    "rotate-api-keys": {
        "task": "src.tasks.rotate_api_keys",
        "schedule": crontab(hour="3", minute="0", day_of_week="mon"),  # Weekly
        "options": {"queue": "maintenance"},
    },
    "health-check-all-nodes": {
        "task": "src.tasks.health_check_all_nodes",
        "schedule": crontab(minute="*/5"),  # Every 5 minutes
        "options": {"queue": "maintenance"},
    },
    "backup-database": {
        "task": "src.tasks.backup_database",
        "schedule": crontab(hour="4", minute="0"),  # Daily at 4 AM
        "options": {"queue": "maintenance"},
    },
    "rotate-logs": {
        "task": "src.tasks.rotate_logs",
        "schedule": crontab(hour="5", minute="0"),  # Daily at 5 AM
        "options": {"queue": "maintenance"},
    },
    "cleanup-old-pages": {
        "task": "src.tasks.cleanup_old_pages",
        "schedule": crontab(hour="6", minute="0", day_of_week="sun"),  # Weekly
        "options": {"queue": "maintenance"},
    },
    # Monitoring Tasks
    "collect-metrics": {
        "task": "src.tasks.collect_metrics",
        "schedule": crontab(minute="*/1"),  # Every minute
        "options": {"queue": "maintenance"},
    },
}


@celery_app.task(bind=True, max_retries=3)
def debug_task(self):
    """Debug task to verify Celery is working."""
    logger.info(f"Request: {self.request!r}")
    return {"status": "ok", "task_id": self.request.id}
