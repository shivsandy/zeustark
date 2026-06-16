"""
ZeusTark - SEO Engine Main Application
Generates and serves SEO-optimized pages, sitemaps, and structured data.
"""

import asyncio
import json
import logging
import os
from contextlib import asynccontextmanager
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List, Optional

from fastapi import FastAPI, HTTPException, Depends
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, FileResponse, Response
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from pydantic import BaseModel, Field
import jinja2

from src.config import settings
from src.page_generator import PageGenerator
from src.sitemap_generator import SitemapGenerator
from src.structured_data import StructuredDataGenerator
from src.internal_linking import InternalLinkGenerator

logging.basicConfig(
    level=getattr(logging, settings.log_level.upper(), logging.INFO),
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger(__name__)

security = HTTPBearer(auto_error=False)

# ── Global State ──
page_generator: Optional[PageGenerator] = None
sitemap_generator: Optional[SitemapGenerator] = None
structured_data_generator: Optional[StructuredDataGenerator] = None
internal_link_generator: Optional[InternalLinkGenerator] = None

# ── Template Engine ──
template_loader = jinja2.FileSystemLoader(searchpath="/app/templates")
template_env = jinja2.Environment(
    loader=template_loader,
    autoescape=True,
    enable_async=False,
)


@asynccontextmanager
async def lifespan(app: FastAPI):
    """Application lifespan manager."""
    global page_generator, sitemap_generator, structured_data_generator, internal_link_generator

    logger.info("Starting ZeusTark SEO Engine...")
    os.makedirs(settings.generated_pages_dir, exist_ok=True)
    os.makedirs(f"{settings.generated_pages_dir}/tools", exist_ok=True)
    os.makedirs(f"{settings.generated_pages_dir}/categories", exist_ok=True)

    page_generator = PageGenerator(template_env, settings)
    sitemap_generator = SitemapGenerator(settings)
    structured_data_generator = StructuredDataGenerator(settings)
    internal_link_generator = InternalLinkGenerator(settings)

    logger.info("ZeusTark SEO Engine started")
    yield
    logger.info("ZeusTark SEO Engine stopped")


app = FastAPI(
    title="ZeusTark SEO Engine",
    description="SEO page generation, sitemaps, and structured data",
    version="1.0.0",
    lifespan=lifespan,
)

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)


async def verify_admin(credentials: Optional[HTTPAuthorizationCredentials] = Depends(security)):
    if credentials is None:
        raise HTTPException(status_code=401, detail="Authentication required")
    if credentials.credentials != settings.admin_password:
        raise HTTPException(status_code=403, detail="Invalid credentials")
    return credentials


# ── API Models ──

class GeneratePageRequest(BaseModel):
    slug: str = Field(..., description="Page slug")
    tool_name: str
    tool_category: str
    tool_description: str
    content: Dict[str, Any]


# ── Health Endpoints ──

@app.get("/health")
async def health_check():
    return {
        "status": "healthy",
        "version": "1.0.0",
        "pages_generated": len(os.listdir(f"{settings.generated_pages_dir}/tools")) if os.path.exists(f"{settings.generated_pages_dir}/tools") else 0,
        "timestamp": datetime.utcnow().isoformat(),
    }


# ── Page Generation API ──

@app.post("/api/v1/pages/generate")
async def generate_page(request: GeneratePageRequest, _=Depends(verify_admin)):
    """Generate an SEO-optimized HTML page for a tool."""
    if page_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    try:
        result = await page_generator.generate_tool_page(
            slug=request.slug,
            tool_name=request.tool_name,
            category=request.tool_category,
            description=request.tool_description,
            content=request.content,
        )
        return {"success": True, "data": result}
    except Exception as e:
        logger.error(f"Page generation error: {e}")
        return {"success": False, "error": str(e)}


@app.post("/api/v1/categories/generate")
async def generate_category_pages(_=Depends(verify_admin)):
    """Generate category landing pages."""
    if page_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    try:
        result = await page_generator.generate_category_pages()
        return {"success": True, "data": result}
    except Exception as e:
        logger.error(f"Category generation error: {e}")
        return {"success": False, "error": str(e)}


# ── Sitemap API ──

@app.post("/api/v1/sitemap/generate")
async def generate_sitemap(_=Depends(verify_admin)):
    """Generate XML sitemap."""
    if sitemap_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    try:
        result = sitemap_generator.generate_sitemap()
        return {"success": True, "data": result}
    except Exception as e:
        logger.error(f"Sitemap generation error: {e}")
        return {"success": False, "error": str(e)}


@app.get("/sitemap.xml")
async def get_sitemap():
    """Serve the sitemap XML file."""
    sitemap_path = f"{settings.generated_pages_dir}/sitemap.xml"
    if os.path.exists(sitemap_path):
        return FileResponse(sitemap_path, media_type="application/xml")
    return Response(content="<urlset xmlns='http://www.sitemaps.org/schemas/sitemap/0.9'></urlset>", media_type="application/xml")


@app.get("/robots.txt")
async def get_robots():
    """Serve robots.txt."""
    content = f"""User-agent: *
Allow: /
Disallow: /api/
Disallow: /admin/
Disallow: /monitoring/

Sitemap: https://{settings.domain}/sitemap.xml
"""
    return Response(content=content, media_type="text/plain")


# ── Structured Data API ──

@app.post("/api/v1/structured-data/generate")
async def generate_structured_data(_=Depends(verify_admin)):
    """Generate JSON-LD structured data for all pages."""
    if structured_data_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    try:
        result = structured_data_generator.generate_all()
        return {"success": True, "data": result}
    except Exception as e:
        logger.error(f"Structured data generation error: {e}")
        return {"success": False, "error": str(e)}


# ── Internal Links API ──

@app.post("/api/v1/internal-links/generate")
async def generate_internal_links(_=Depends(verify_admin)):
    """Generate internal links between pages."""
    if internal_link_generator is None:
        raise HTTPException(status_code=503, detail="Service not ready")

    try:
        result = internal_link_generator.generate_all()
        return {"success": True, "data": result}
    except Exception as e:
        logger.error(f"Internal links generation error: {e}")
        return {"success": False, "error": str(e)}


# ── Serve Generated Pages ──

@app.get("/tools/{slug}", response_class=HTMLResponse)
async def get_tool_page(slug: str):
    """Serve a generated tool page."""
    page_path = f"{settings.generated_pages_dir}/tools/{slug}/index.html"
    if os.path.exists(page_path):
        with open(page_path, "r") as f:
            return f.read()
    raise HTTPException(status_code=404, detail=f"Tool page '{slug}' not found")


@app.get("/categories/{category}", response_class=HTMLResponse)
async def get_category_page(category: str):
    """Serve a generated category page."""
    page_path = f"{settings.generated_pages_dir}/categories/{category}/index.html"
    if os.path.exists(page_path):
        with open(page_path, "r") as f:
            return f.read()
    raise HTTPException(status_code=404, detail=f"Category page '{category}' not found")


@app.get("/api/v1/pages/list")
async def list_pages():
    """List all generated pages."""
    tools_dir = f"{settings.generated_pages_dir}/tools"
    categories_dir = f"{settings.generated_pages_dir}/categories"

    tools = []
    if os.path.exists(tools_dir):
        tools = [d for d in os.listdir(tools_dir) if os.path.isdir(f"{tools_dir}/{d}")]

    categories = []
    if os.path.exists(categories_dir):
        categories = [d for d in os.listdir(categories_dir) if os.path.isdir(f"{categories_dir}/{d}")]

    return {
        "success": True,
        "data": {
            "tools": sorted(tools),
            "categories": sorted(categories),
            "total_tools": len(tools),
            "total_categories": len(categories),
        }
    }
