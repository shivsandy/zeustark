"""ZeusTark - SEO Engine Configuration."""

import os
from typing import Optional
from pydantic_settings import BaseSettings


class Settings(BaseSettings):
    """SEO Engine settings loaded from environment variables."""

    # ── Domain ──
    domain: str = "localhost"

    # ── Admin ──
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
    generated_pages_dir: str = "/app/generated"
    log_level: str = "INFO"
    debug: bool = False

    class Config:
        env_file = ".env"
        case_sensitive = False


settings = Settings()
