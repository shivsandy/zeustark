"""
ZeusTark - Scheduler Module
Provides additional scheduling and automation capabilities beyond Celery Beat.
"""

import asyncio
import logging
from datetime import datetime, timedelta
from typing import Any, Callable, Dict, List, Optional

from src.tasks import (
    generate_tool_content,
    update_sitemap,
    health_check_all_nodes,
    backup_database,
    rotate_logs,
)

logger = logging.getLogger(__name__)


class Scheduler:
    """
    Advanced scheduler for managing task automation workflows.
    Complements Celery Beat with programmatic scheduling and conditional execution.
    """

    def __init__(self):
        self.scheduled_tasks: Dict[str, Dict[str, Any]] = {}
        self.task_history: List[Dict[str, Any]] = []
        self._running = False

    def register_task(
        self,
        name: str,
        task_func: Callable,
        interval_minutes: int,
        enabled: bool = True,
        conditions: Optional[List[Callable]] = None,
    ):
        """Register a scheduled task."""
        self.scheduled_tasks[name] = {
            "task_func": task_func,
            "interval_minutes": interval_minutes,
            "enabled": enabled,
            "conditions": conditions or [],
            "last_run": None,
            "next_run": datetime.utcnow(),
            "run_count": 0,
        }
        logger.info(f"Registered task: {name} (every {interval_minutes} min)")

    def unregister_task(self, name: str):
        """Unregister a scheduled task."""
        if name in self.scheduled_tasks:
            del self.scheduled_tasks[name]
            logger.info(f"Unregistered task: {name}")

    async def run_task(self, name: str) -> Dict[str, Any]:
        """Execute a single task."""
        task_config = self.scheduled_tasks.get(name)
        if not task_config:
            return {"status": "error", "message": f"Task '{name}' not found"}

        if not task_config["enabled"]:
            return {"status": "skipped", "message": f"Task '{name}' is disabled"}

        # Check conditions
        for condition in task_config["conditions"]:
            try:
                if not condition():
                    logger.info(f"Task '{name}' skipped: condition not met")
                    return {"status": "skipped", "message": "Condition not met"}
            except Exception as e:
                logger.warning(f"Condition check failed for '{name}': {e}")

        # Execute task
        logger.info(f"Running task: {name}")
        start_time = datetime.utcnow()

        try:
            result = task_config["task_func"].delay() if hasattr(task_config["task_func"], "delay") else await task_config["task_func"]()

            task_config["last_run"] = datetime.utcnow()
            task_config["next_run"] = datetime.utcnow() + timedelta(minutes=task_config["interval_minutes"])
            task_config["run_count"] += 1

            execution_time = (datetime.utcnow() - start_time).total_seconds()

            history_entry = {
                "task": name,
                "status": "success",
                "started_at": start_time.isoformat(),
                "execution_time_seconds": execution_time,
                "result": str(result)[:200],
            }
            self.task_history.append(history_entry)

            # Keep history manageable
            if len(self.task_history) > 1000:
                self.task_history = self.task_history[-500:]

            logger.info(f"Task '{name}' completed in {execution_time:.2f}s")
            return {"status": "success", "execution_time": execution_time, "result": str(result)[:200]}

        except Exception as e:
            logger.error(f"Task '{name}' failed: {e}")

            history_entry = {
                "task": name,
                "status": "failed",
                "started_at": start_time.isoformat(),
                "error": str(e),
            }
            self.task_history.append(history_entry)

            return {"status": "failed", "error": str(e)}

    async def run_all_due_tasks(self) -> List[Dict[str, Any]]:
        """Run all tasks that are due for execution."""
        results = []
        now = datetime.utcnow()

        for name, config in self.scheduled_tasks.items():
            if config["enabled"] and config["next_run"] <= now:
                result = await self.run_task(name)
                results.append(result)

        return results

    async def run_loop(self, check_interval_seconds: int = 30):
        """Main scheduler loop."""
        self._running = True
        logger.info(f"Scheduler loop started (check interval: {check_interval_seconds}s)")

        while self._running:
            try:
                await self.run_all_due_tasks()
            except Exception as e:
                logger.error(f"Scheduler loop error: {e}")

            await asyncio.sleep(check_interval_seconds)

    def stop(self):
        """Stop the scheduler loop."""
        self._running = False
        logger.info("Scheduler stopped")

    def get_status(self) -> Dict[str, Any]:
        """Get current scheduler status."""
        now = datetime.utcnow()
        return {
            "running": self._running,
            "total_tasks": len(self.scheduled_tasks),
            "active_tasks": sum(1 for t in self.scheduled_tasks.values() if t["enabled"]),
            "total_executions": sum(t["run_count"] for t in self.scheduled_tasks.values()),
            "history_size": len(self.task_history),
            "tasks": {
                name: {
                    "enabled": config["enabled"],
                    "interval_minutes": config["interval_minutes"],
                    "last_run": config["last_run"].isoformat() if config["last_run"] else None,
                    "next_run": config["next_run"].isoformat(),
                    "run_count": config["run_count"],
                    "due": config["next_run"] <= now,
                }
                for name, config in self.scheduled_tasks.items()
            },
            "recent_history": self.task_history[-10:] if self.task_history else [],
        }

    def get_task_history(self, limit: int = 50) -> List[Dict[str, Any]]:
        """Get recent task execution history."""
        return self.task_history[-limit:] if self.task_history else []


# ── Default Scheduler Instance ──

async def create_default_scheduler() -> Scheduler:
    """Create and configure the default scheduler with standard tasks."""
    scheduler = Scheduler()

    # Register default tasks
    scheduler.register_task(
        "generate_tool_content",
        generate_tool_content,
        interval_minutes=360,  # Every 6 hours
    )

    scheduler.register_task(
        "update_sitemap",
        update_sitemap,
        interval_minutes=240,  # Every 4 hours
    )

    scheduler.register_task(
        "health_check",
        health_check_all_nodes,
        interval_minutes=5,  # Every 5 minutes
    )

    scheduler.register_task(
        "backup",
        backup_database,
        interval_minutes=1440,  # Daily
    )

    scheduler.register_task(
        "rotate_logs",
        rotate_logs,
        interval_minutes=1440,  # Daily
    )

    return scheduler
