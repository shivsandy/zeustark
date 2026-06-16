"""
ZeusTark - OpenRouter Manager
Handles API key rotation, rate limiting, failover, and LLM requests
across multiple OpenRouter API keys.
"""

import asyncio
import hashlib
import json
import logging
import time
from datetime import datetime, timedelta
from typing import Any, Dict, List, Optional, Tuple
from dataclasses import dataclass, field

import httpx
from tenacity import retry, stop_after_attempt, wait_exponential, retry_if_exception_type

from src.config import settings

logger = logging.getLogger(__name__)


@dataclass
class APIKeyStatus:
    """Status tracking for a single API key."""
    key: str
    key_hash: str = ""
    is_active: bool = True
    last_used: Optional[datetime] = None
    last_health_check: Optional[datetime] = None
    health_check_passed: bool = True
    consecutive_failures: int = 0
    total_requests: int = 0
    total_errors: int = 0
    rate_limit_until: Optional[datetime] = None
    quota_exhausted: bool = False

    def __post_init__(self):
        self.key_hash = hashlib.sha256(self.key.encode()).hexdigest()[:12]

    def record_success(self):
        """Record a successful API call."""
        self.last_used = datetime.utcnow()
        self.total_requests += 1
        self.consecutive_failures = 0
        self.is_active = True

    def record_error(self, status_code: Optional[int] = None):
        """Record an API error."""
        self.last_used = datetime.utcnow()
        self.total_errors += 1
        self.consecutive_failures += 1

        if status_code == 429:
            # Rate limited - cool down for 60 seconds
            self.rate_limit_until = datetime.utcnow() + timedelta(seconds=60)
            logger.warning(f"Key {self.key_hash} rate limited until {self.rate_limit_until}")
        elif status_code == 402 or status_code == 403:
            # Quota exhausted or forbidden
            self.quota_exhausted = True
            self.is_active = False
            logger.warning(f"Key {self.key_hash} quota exhausted or forbidden")
        elif status_code and 500 <= status_code < 600:
            # Server error - brief cool down
            self.rate_limit_until = datetime.utcnow() + timedelta(seconds=30)

        # Deactivate key after 5 consecutive failures
        if self.consecutive_failures >= 5:
            self.is_active = False
            logger.error(f"Key {self.key_hash} deactivated after {self.consecutive_failures} consecutive failures")


class OpenRouterManager:
    """
    Manages multiple OpenRouter API keys with automatic:
    - Key rotation (round-robin)
    - Rate limiting and failover
    - Health checking
    - Load balancing
    - Usage analytics
    """

    def __init__(self):
        self.keys: List[APIKeyStatus] = []
        self.current_key_index = 0
        self._lock = asyncio.Lock()
        self._client: Optional[httpx.AsyncClient] = None
        self._usage_stats: Dict[str, Any] = {
            "total_requests": 0,
            "total_tokens": 0,
            "total_cost": 0.0,
            "failovers": 0,
            "rate_limits_hit": 0,
            "by_key": {},
            "by_model": {},
            "started_at": datetime.utcnow().isoformat(),
        }

        # Initialize keys from settings
        self._initialize_keys()

    def _initialize_keys(self):
        """Initialize API key statuses from configuration."""
        for key in settings.openrouter_api_keys:
            self.keys.append(APIKeyStatus(key=key))
        logger.info(f"Initialized {len(self.keys)} OpenRouter API keys")

    async def _get_client(self) -> httpx.AsyncClient:
        """Get or create HTTP client."""
        if self._client is None or self._client.is_closed:
            self._client = httpx.AsyncClient(
                timeout=httpx.Timeout(settings.openrouter_timeout_seconds),
                limits=httpx.Limits(max_keepalive_connections=10, max_connections=20),
            )
        return self._client

    async def _select_best_key(self) -> Optional[APIKeyStatus]:
        """
        Select the best available API key using round-robin with health awareness.
        Returns None if no keys are available.
        """
        if not self.keys:
            logger.error("No API keys configured")
            return None

        async with self._lock:
            # Try to find an active, non-rate-limited key starting from current index
            for _ in range(len(self.keys)):
                self.current_key_index = (self.current_key_index + 1) % len(self.keys)
                key_status = self.keys[self.current_key_index]

                if not key_status.is_active:
                    continue

                if key_status.quota_exhausted:
                    continue

                if key_status.rate_limit_until and key_status.rate_limit_until > datetime.utcnow():
                    continue

                return key_status

            # If all keys are rate-limited, wait for the shortest cool-down
            rate_limited_keys = [
                k for k in self.keys
                if k.rate_limit_until and k.rate_limit_until > datetime.utcnow()
            ]

            if rate_limited_keys:
                earliest_unlock = min(k.rate_limit_until for k in rate_limited_keys)
                wait_seconds = (earliest_unlock - datetime.utcnow()).total_seconds()
                if wait_seconds > 0:
                    logger.info(f"All keys rate-limited. Waiting {wait_seconds:.0f}s for key recovery...")
                    await asyncio.sleep(min(wait_seconds, 60))
                    # Try again recursively
                    return await self._select_best_key()

            # If all keys are exhausted, try to force-reactivate the healthiest one
            healthy_keys = sorted(
                [k for k in self.keys if not k.quota_exhausted],
                key=lambda k: k.consecutive_failures
            )

            if healthy_keys:
                best = healthy_keys[0]
                best.is_active = True
                best.rate_limit_until = None
                logger.warning(f"Forcing reactivation of key {best.key_hash} as last resort")
                return best

            logger.error("No available API keys - all keys exhausted or rate-limited")
            return None

    @retry(
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=2, max=10),
        retry=retry_if_exception_type((httpx.HTTPError, asyncio.TimeoutError)),
    )
    async def chat_completion(
        self,
        messages: List[Dict[str, str]],
        model: Optional[str] = None,
        temperature: float = 0.7,
        max_tokens: int = 1024,
    ) -> Dict[str, Any]:
        """
        Send a chat completion request to OpenRouter with automatic failover.

        Args:
            messages: List of message dicts with 'role' and 'content'
            model: Model to use (defaults to configured model)
            temperature: Temperature for generation (0.0 - 2.0)
            max_tokens: Maximum tokens to generate

        Returns:
            API response dict

        Raises:
            RuntimeError: If no API keys are available
        """
        model = model or settings.openrouter_model

        # Select best key
        key_status = await self._select_best_key()
        if not key_status:
            # Try fallback model
            logger.warning(f"Trying fallback model: {settings.openrouter_fallback_model}")
            key_status = await self._select_best_key()
            if not key_status:
                raise RuntimeError("No available API keys for OpenRouter request")
            model = settings.openrouter_fallback_model

        client = await self._get_client()

        headers = {
            "Authorization": f"Bearer {key_status.key}",
            "Content-Type": "application/json",
            "HTTP-Referer": f"https://{settings.domain}",
            "X-Title": "ZeusTark",
        }

        payload = {
            "model": model,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": max_tokens,
        }

        try:
            logger.info(
                f"Sending request with key {key_status.key_hash} "
                f"using model {model}"
            )

            response = await client.post(
                f"{settings.openrouter_base_url}/chat/completions",
                headers=headers,
                json=payload,
            )

            if response.status_code == 200:
                result = response.json()
                key_status.record_success()

                # Track usage
                usage = result.get("usage", {})
                self._usage_stats["total_requests"] += 1
                self._usage_stats["total_tokens"] += usage.get("total_tokens", 0)

                # Track by key
                key_hash = key_status.key_hash
                if key_hash not in self._usage_stats["by_key"]:
                    self._usage_stats["by_key"][key_hash] = {"requests": 0, "tokens": 0, "errors": 0}
                self._usage_stats["by_key"][key_hash]["requests"] += 1
                self._usage_stats["by_key"][key_hash]["tokens"] += usage.get("total_tokens", 0)

                # Track by model
                if model not in self._usage_stats["by_model"]:
                    self._usage_stats["by_model"][model] = {"requests": 0, "tokens": 0}
                self._usage_stats["by_model"][model]["requests"] += 1
                self._usage_stats["by_model"][model]["tokens"] += usage.get("total_tokens", 0)

                return result

            elif response.status_code == 429:
                key_status.record_error(429)
                self._usage_stats["rate_limits_hit"] += 1
                logger.warning(f"Rate limited on key {key_status.key_hash}, trying next key...")
                # Try next key
                return await self.chat_completion(messages, model, temperature, max_tokens)

            else:
                key_status.record_error(response.status_code)
                logger.error(
                    f"OpenRouter API error: {response.status_code} "
                    f"on key {key_status.key_hash}: {response.text[:200]}"
                )
                self._usage_stats["failovers"] += 1
                # Try next key
                return await self.chat_completion(messages, model, temperature, max_tokens)

        except httpx.TimeoutException:
            logger.warning(f"Timeout on key {key_status.key_hash}")
            key_status.record_error()
            self._usage_stats["failovers"] += 1
            return await self.chat_completion(messages, model, temperature, max_tokens)

        except Exception as e:
            logger.error(f"Unexpected error with key {key_status.key_hash}: {e}")
            key_status.record_error()
            self._usage_stats["failovers"] += 1
            raise

    async def health_check_keys(self):
        """Check health of all API keys and reactivate if they've recovered."""
        logger.info("Running health check on all API keys...")

        for key_status in self.keys:
            try:
                client = await self._get_client()
                headers = {
                    "Authorization": f"Bearer {key_status.key}",
                    "Content-Type": "application/json",
                }

                response = await client.get(
                    f"{settings.openrouter_base_url}/auth/key",
                    headers=headers,
                    timeout=10,
                )

                if response.status_code == 200:
                    key_status.health_check_passed = True
                    key_status.is_active = True
                    key_status.quota_exhausted = False
                    key_status.rate_limit_until = None
                    key_status.consecutive_failures = 0
                    logger.info(f"Key {key_status.key_hash} health check: PASSED")
                else:
                    key_status.health_check_passed = False
                    logger.warning(f"Key {key_status.key_hash} health check: FAILED ({response.status_code})")

                key_status.last_health_check = datetime.utcnow()

            except Exception as e:
                logger.error(f"Health check error for key {key_status.key_hash}: {e}")
                key_status.health_check_passed = False

    async def rotate_keys(self):
        """
        Rotate API key priorities to distribute load.
        This shifts the starting index for round-robin selection.
        """
        async with self._lock:
            self.current_key_index = (self.current_key_index + 5) % len(self.keys)
            logger.info(f"API key rotation: new starting index {self.current_key_index}")

    def get_usage_stats(self) -> Dict[str, Any]:
        """Get current usage statistics."""
        stats = dict(self._usage_stats)
        stats["active_keys"] = sum(1 for k in self.keys if k.is_active)
        stats["total_keys"] = len(self.keys)
        stats["keys"] = [
            {
                "hash": k.key_hash,
                "active": k.is_active,
                "requests": k.total_requests,
                "errors": k.total_errors,
                "consecutive_failures": k.consecutive_failures,
                "quota_exhausted": k.quota_exhausted,
            }
            for k in self.keys
        ]
        stats["current_time"] = datetime.utcnow().isoformat()
        return stats

    async def close(self):
        """Clean up resources."""
        if self._client and not self._client.is_closed:
            await self._client.aclose()
