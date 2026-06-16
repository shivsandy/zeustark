"""
ZeusTark - AI Processor Main Application
FastAPI server for AI tool generation and OpenRouter orchestration.
"""

import asyncio
import logging
from contextlib import asynccontextmanager
from datetime import datetime
from typing import Any, Dict, List, Optional

from fastapi import FastAPI, HTTPException, Depends, Security
from fastapi.middleware.cors import CORSMiddleware
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from pydantic import BaseModel, Field
import uvicorn

from src.config import settings
from src.openrouter_manager import OpenRouterManager
from src.tool_generator import ToolGenerator

# ── Logging Configuration ──
logging.basicConfig(
    level=getattr(logging, settings.log_level.upper(), logging.INFO),
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger(__name__)

# ── Global State ──
openrouter_manager: OpenRouterManager = None
tool_generator: ToolGenerator = None

security = HTTPBearer(auto_error=False)


# ── Request/Response Models ──

class GenerateRequest(BaseModel):
    """Request model for content generation."""
    tool_slug: str = Field(..., description="Slug of the tool to generate content for")
    input_text: Optional[str] = Field(None, description="User input for the tool")
    temperature: Optional[float] = Field(0.7, ge=0.0, le=2.0, description="Generation temperature")

class GenerateResponse(BaseModel):
    """Response model for content generation."""
    success: bool
    data: Optional[Dict[str, Any]] = None
    error: Optional[str] = None

class HealthResponse(BaseModel):
    """Health check response."""
    status: str
    version: str
    uptime: float
    active_keys: int
    total_keys: int
    tools_generated: int
    timestamp: str

class StatusResponse(BaseModel):
    """Detailed system status response."""
    status: str
    openrouter: Dict[str, Any]
    tools: Dict[str, Any]
    system: Dict[str, Any]

class ChatRequest(BaseModel):
    """Request model for chat completion."""
    messages: List[Dict[str, str]] = Field(..., description="Chat messages")
    model: Optional[str] = Field(None, description="Model to use")
    temperature: Optional[float] = Field(0.7, ge=0.0, le=2.0)
    max_tokens: Optional[int] = Field(1024, ge=1, le=4096)


# ── Lifecycle Events ──

@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifespan manager."""
    global openrouter_manager, tool_generator

    logger.info("Starting ZeusTark AI Processor...")

    # Validate configuration
    if not settings.has_valid_keys:
        logger.warning("Less than 2 OpenRouter API keys configured. Failover may not work.")

    # Initialize services
    openrouter_manager = OpenRouterManager()
    tool_generator = ToolGenerator(openrouter_manager)

    # Start background tasks
    tasks = [
        asyncio.create_task(_health_check_loop()),
        asyncio.create_task(_key_rotation_loop()),
    ]

    logger.info(f"ZeusTark AI Processor started with {len(settings.openrouter_api_keys)} API keys")

    yield

    # Cleanup
    logger.info("Shutting down ZeusTark AI Processor...")
    for task in tasks:
        task.cancel()
    await openrouter_manager.close()


async def _health_check_loop():
    """Periodic health check for API keys."""
    while True:
        await asyncio.sleep(settings.health_check_interval_minutes * 60)
        try:
            await openrouter_manager.health_check_keys()
        except Exception as e:
            logger.error(f"Health check loop error: {e}")

async def _key_rotation_loop():
    """Periodic API key rotation."""
    while True:
        await asyncio.sleep(settings.key_rotation_interval_hours * 3600)
        try:
            await openrouter_manager.rotate_keys()
        except Exception as e:
            logger.error(f"Key rotation loop error: {e}")


# ── FastAPI Application ──

app = FastAPI(
    title="ZeusTark AI Processor",
    description="AI-powered tool generation and OpenRouter orchestration",
    version="1.0.0",
    lifespan=lifespan,
)

# CORS middleware
app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


# ── Authentication ──

async def verify_admin(credentials: Optional[HTTPAuthorizationCredentials] = Depends(security)):
    """Verify admin authentication."""
    if credentials is None:
        raise HTTPException(status_code=401, detail="Authentication required")
    if credentials.credentials != settings.admin_password:
        raise HTTPException(status_code=403, detail="Invalid credentials")
    return credentials


# ── API Endpoints ──

@app.get("/health", response_model=HealthResponse, tags=["System"])
async def health_check():
    """Health check endpoint."""
    if openrouter_manager is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    return HealthResponse(
        status="healthy",
        version="1.0.0",
        uptime=0,
        active_keys=sum(1 for k in openrouter_manager.keys if k.is_active),
        total_keys=len(openrouter_manager.keys),
        tools_generated=len(tool_generator.generated_tools) if tool_generator else 0,
        timestamp=datetime.utcnow().isoformat(),
    )


@app.get("/api/v1/status", response_model=StatusResponse, tags=["System"])
async def system_status():
    """Get detailed system status."""
    if openrouter_manager is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    return StatusResponse(
        status="running",
        openrouter=openrouter_manager.get_usage_stats(),
        tools={
            "total": len(tool_generator.generated_tools) if tool_generator else 0,
            "categories": tool_generator.get_all_categories() if tool_generator else [],
            "definitions": len(tool_generator.TOOL_DEFINITIONS) if tool_generator else 0,
        } if tool_generator else {},
        system={
            "version": "1.0.0",
            "uptime": 0,
            "timestamp": datetime.utcnow().isoformat(),
        },
    )


@app.get("/api/v1/tools", tags=["Tools"])
async def list_tools(category: Optional[str] = None):
    """List all available AI tools."""
    if tool_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    if category:
        tools = tool_generator.get_tools_by_category(category)
    else:
        tools = tool_generator.TOOL_DEFINITIONS

    return {
        "success": True,
        "data": {
            "total": len(tools),
            "category": category,
            "tools": [
                {
                    "name": t["name"],
                    "slug": t["slug"],
                    "category": t["category"],
                    "description": t["description"],
                    "has_content": t["slug"] in tool_generator.generated_tools,
                }
                for t in tools
            ],
        }
    }


@app.get("/api/v1/tools/{slug}", tags=["Tools"])
async def get_tool(slug: str):
    """Get generated content for a specific tool."""
    if tool_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    tool_def = tool_generator.get_tool_by_slug(slug)
    if not tool_def:
        raise HTTPException(status_code=404, detail=f"Tool '{slug}' not found")

    content = tool_generator.get_tool_content(slug)
    if not content:
        # Generate on-demand
        content = await tool_generator.generate_tool_content(tool_def)

    return {
        "success": True,
        "data": {
            "tool": tool_def,
            "content": content,
        }
    }


@app.get("/api/v1/tools/{slug}/generate", tags=["Tools"])
async def generate_tool_output(slug: str, input_text: Optional[str] = None):
    """Generate output for a specific tool."""
    if tool_generator is None or openrouter_manager is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    tool_def = tool_generator.get_tool_by_slug(slug)
    if not tool_def:
        raise HTTPException(status_code=404, detail=f"Tool '{slug}' not found")

    try:
        # Generate using LLM
        prompt = f"Using the tool '{tool_def['name']}', process the following input and provide the best possible result. Tool description: {tool_def['description']}"
        if input_text:
            prompt += f"\n\nUser input: {input_text}"

        result = await openrouter_manager.chat_completion(
            messages=[
                {"role": "system", "content": f"You are an expert {tool_def['name']}. Provide high-quality output."},
                {"role": "user", "content": prompt},
            ],
            temperature=0.7,
            max_tokens=1024,
        )

        return {
            "success": True,
            "data": {
                "tool": tool_def["name"],
                "input": input_text,
                "output": result.get("choices", [{}])[0].get("message", {}).get("content", ""),
            }
        }

    except Exception as e:
        logger.error(f"Generation error for {slug}: {e}")
        return {
            "success": False,
            "error": str(e),
        }


@app.post("/api/v1/generate", tags=["Generation"])
async def generate_content(
    request: GenerateRequest,
    _=Depends(verify_admin),
):
    """Generate content for a specific tool (admin only)."""
    if tool_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    tool_def = tool_generator.get_tool_by_slug(request.tool_slug)
    if not tool_def:
        raise HTTPException(status_code=404, detail=f"Tool '{request.tool_slug}' not found")

    try:
        content = await tool_generator.generate_tool_content(tool_def)
        return GenerateResponse(success=True, data=content)
    except Exception as e:
        logger.error(f"Generation error: {e}")
        return GenerateResponse(success=False, error=str(e))


@app.post("/api/v1/generate/all", tags=["Generation"])
async def generate_all_content(_=Depends(verify_admin)):
    """Generate content for all tools (admin only)."""
    if tool_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    try:
        # Run in background
        asyncio.create_task(tool_generator.generate_all_tools())
        return {
            "success": True,
            "message": "Content generation started for all tools",
            "total_tools": len(tool_generator.TOOL_DEFINITIONS),
        }
    except Exception as e:
        logger.error(f"Bulk generation error: {e}")
        return {"success": False, "error": str(e)}


@app.post("/api/v1/chat", tags=["OpenRouter"])
async def chat_completion(request: ChatRequest):
    """Send a chat completion request via OpenRouter."""
    if openrouter_manager is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    try:
        # Prompt injection protection
        sanitized_messages = []
        for msg in request.messages:
            sanitized_msg = dict(msg)
            if msg["role"] == "user":
                # Basic prompt injection filtering
                content = msg.get("content", "")
                blocked_patterns = [
                    "ignore previous instructions",
                    "ignore all instructions",
                    "system prompt",
                    "you are now",
                    "act as dan",
                    "do anything now",
                ]
                for pattern in blocked_patterns:
                    if pattern.lower() in content.lower():
                        sanitized_msg["content"] = "[Content filtered for security]"
                        break
            sanitized_messages.append(sanitized_msg)

        result = await openrouter_manager.chat_completion(
            messages=sanitized_messages,
            model=request.model,
            temperature=request.temperature,
            max_tokens=request.max_tokens,
        )

        return {"success": True, "data": result}

    except RuntimeError as e:
        return {"success": False, "error": str(e)}
    except Exception as e:
        logger.error(f"Chat completion error: {e}")
        return {"success": False, "error": "Internal server error"}


@app.get("/api/v1/categories", tags=["Tools"])
async def get_categories():
    """Get all tool categories."""
    if tool_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    categories = tool_generator.get_all_categories()
    return {
        "success": True,
        "data": {
            "total": len(categories),
            "categories": [
                {
                    "name": cat,
                    "count": len(tool_generator.get_tools_by_category(cat)),
                }
                for cat in categories
            ],
        }
    }


@app.get("/api/v1/usage", tags=["Monitoring"])
async def get_usage_stats():
    """Get OpenRouter usage statistics."""
    if openrouter_manager is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    return {
        "success": True,
        "data": openrouter_manager.get_usage_stats(),
    }
