"""ZeusTark - AI Processor Configuration Module."""

import os
from typing import List, Optional
from pydantic_settings import BaseSettings
from pydantic import Field


class Settings(BaseSettings):
    """Application settings loaded from environment variables."""

    # ── OpenRouter Configuration ──
    openrouter_api_key_1: Optional[str] = None
    openrouter_api_key_2: Optional[str] = None
    openrouter_api_key_3: Optional[str] = None
    openrouter_api_key_4: Optional[str] = None
    openrouter_api_key_5: Optional[str] = None
    openrouter_api_key_6: Optional[str] = None
    openrouter_api_key_7: Optional[str] = None
    openrouter_api_key_8: Optional[str] = None

    openrouter_base_url: str = "https://openrouter.ai/api/v1"
    openrouter_model: str = "google/gemini-2.0-flash-free:free"
    openrouter_fallback_model: str = "meta-llama/llama-3.2-3b-instruct:free"
    openrouter_timeout_seconds: int = 30
    openrouter_max_retries: int = 3
    key_rotation_interval_hours: int = 24
    health_check_interval_minutes: int = 5

    # ── Admin ──
    admin_email: str = "admin@zeustark.local"
    admin_password: str = "admin"

    # ── Affiliate IDs ──
    amazon_affiliate_id: Optional[str] = None
    shareasale_id: Optional[str] = None
    impact_id: Optional[str] = None

    # ── Redis ──
    redis_password: str = "redis123"
    redis_host: str = "172.20.0.31"
    redis_port: int = 6379

    # ── Application ──
    cache_ttl_seconds: int = 3600
    rate_limit_per_minute: int = 60
    rate_limit_per_hour: int = 1000
    max_tools: int = 100
    tools_per_batch: int = 5
    generation_interval_hours: int = 6
    debug: bool = False
    log_level: str = "INFO"

    # ── Domain ──
    domain: str = "localhost"

    @property
    def openrouter_api_keys(self) -> List[str]:
        """Get all configured OpenRouter API keys."""
        keys = []
        for i in range(1, 9):
            key = getattr(self, f"openrouter_api_key_{i}")
            if key:
                keys.append(key)
        return keys

    @property
    def redis_url(self) -> str:
        """Get Redis connection URL."""
        return f"redis://:{self.redis_password}@{self.redis_host}:{self.redis_port}/0"

    @property
    def has_valid_keys(self) -> bool:
        """Check if at least 2 API keys are configured."""
        return len(self.openrouter_api_keys) >= 2

    class Config:
        env_file = ".env"
        case_sensitive = False


# Global settings instance
settings = Settings()
