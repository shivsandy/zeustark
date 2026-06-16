"""
ZeusTark - Page Generator
Generates SEO-optimized HTML pages from templates with structured data.
"""

import json
import logging
import os
from datetime import datetime
from pathlib import Path
from typing import Any, Dict, List, Optional
from urllib.parse import quote

import jinja2

logger = logging.getLogger(__name__)

# Tool definitions (shared with AI Processor)
TOOL_DEFINITIONS: List[Dict[str, str]] = [
    {"name": "AI Title Generator", "category": "Content Writing", "slug": "ai-title-generator",
     "description": "Generate catchy, SEO-optimized titles for your content"},
    {"name": "AI Meta Description Generator", "category": "SEO", "slug": "ai-meta-description-generator",
     "description": "Create compelling meta descriptions that improve click-through rates"},
    {"name": "AI Product Description Generator", "category": "E-commerce", "slug": "ai-product-description-generator",
     "description": "Write persuasive product descriptions that drive sales"},
    {"name": "AI Blog Outline Generator", "category": "Content Writing", "slug": "ai-blog-outline-generator",
     "description": "Create structured blog post outlines in seconds"},
    {"name": "AI Email Subject Line Generator", "category": "Marketing", "slug": "ai-email-subject-generator",
     "description": "Generate high-open-rate email subject lines"},
    {"name": "AI YouTube Description Generator", "category": "Video", "slug": "ai-youtube-description-generator",
     "description": "Write optimized YouTube descriptions with timestamps and keywords"},
    {"name": "AI Hashtag Generator", "category": "Social Media", "slug": "ai-hashtag-generator",
     "description": "Generate trending hashtags for maximum reach"},
    {"name": "AI Keyword Generator", "category": "SEO", "slug": "ai-keyword-generator",
     "description": "Find long-tail keywords with high search potential"},
    {"name": "AI Business Name Generator", "category": "Business", "slug": "ai-business-name-generator",
     "description": "Generate creative, available business names"},
    {"name": "AI Social Media Caption Generator", "category": "Social Media", "slug": "ai-social-media-caption-generator",
     "description": "Write engaging social media captions for any platform"},
    {"name": "AI Landing Page Copy Generator", "category": "Marketing", "slug": "ai-landing-page-copy-generator",
     "description": "Write conversion-focused landing page copy"},
    {"name": "AI Ad Copy Generator", "category": "Marketing", "slug": "ai-ad-copy-generator",
     "description": "Generate high-converting ad copy for Google and social ads"},
    {"name": "AI Call to Action Generator", "category": "Marketing", "slug": "ai-cta-generator",
     "description": "Create compelling calls-to-action that boost conversions"},
    {"name": "AI Email Newsletter Generator", "category": "Marketing", "slug": "ai-email-newsletter-generator",
     "description": "Write engaging email newsletters your subscribers will love"},
    {"name": "AI Sales Page Generator", "category": "Marketing", "slug": "ai-sales-page-generator",
     "description": "Generate persuasive sales pages that convert"},
    {"name": "AI Press Release Generator", "category": "PR", "slug": "ai-press-release-generator",
     "description": "Write professional press releases that get media coverage"},
    {"name": "AI Value Proposition Generator", "category": "Marketing", "slug": "ai-value-proposition-generator",
     "description": "Craft unique value propositions that differentiate your brand"},
    {"name": "AI Customer Avatar Generator", "category": "Marketing", "slug": "ai-customer-avatar-generator",
     "description": "Create detailed customer personas for targeted marketing"},
    {"name": "AI SWOT Analysis Generator", "category": "Business", "slug": "ai-swot-analysis-generator",
     "description": "Generate comprehensive SWOT analyses for any business"},
    {"name": "AI Marketing Funnel Generator", "category": "Marketing", "slug": "ai-marketing-funnel-generator",
     "description": "Design effective marketing funnels step by step"},
    {"name": "AI SEO Title Tag Generator", "category": "SEO", "slug": "ai-seo-title-tag-generator",
     "description": "Optimize your title tags for better search rankings"},
    {"name": "AI SEO Content Brief Generator", "category": "SEO", "slug": "ai-seo-content-brief-generator",
     "description": "Create comprehensive SEO content briefs for writers"},
    {"name": "AI Internal Link Suggester", "category": "SEO", "slug": "ai-internal-link-suggester",
     "description": "Find internal linking opportunities to boost SEO"},
    {"name": "AI Schema Markup Generator", "category": "SEO", "slug": "ai-schema-markup-generator",
     "description": "Generate JSON-LD schema markup for rich snippets"},
    {"name": "AI Alt Text Generator", "category": "SEO", "slug": "ai-alt-text-generator",
     "description": "Write SEO-optimized alt text for images"},
]


class PageGenerator:
    """Generates SEO-optimized HTML pages from Jinja2 templates."""

    def __init__(self, template_env: jinja2.Environment, settings):
        self.template_env = template_env
        self.settings = settings
        self.generated_dir = settings.generated_pages_dir

        # Categories from tool definitions
        self.categories: Dict[str, List[Dict]] = {}
        for tool in TOOL_DEFINITIONS:
            cat = tool["category"]
            if cat not in self.categories:
                self.categories[cat] = []
            self.categories[cat].append(tool)

    async def generate_tool_page(
        self,
        slug: str,
        tool_name: str,
        category: str,
        description: str,
        content: Dict[str, Any],
    ) -> Dict[str, Any]:
        """Generate a complete SEO-optimized HTML page for a tool.

        Args:
            slug: URL slug for the tool
            tool_name: Display name of the tool
            category: Tool category
            description: Short description
            content: Generated content dict with sections, keywords, faq etc.

        Returns:
            Dict with generated page info
        """
        page_dir = f"{self.generated_dir}/tools/{slug}"
        os.makedirs(page_dir, exist_ok=True)

        # Build page data
        page_data = {
            "site_name": "ZeusTark",
            "domain": self.settings.domain,
            "tool_name": tool_name,
            "slug": slug,
            "category": category,
            "description": description,
            "h1_title": content.get("h1_title", tool_name),
            "meta_description": content.get("meta_description", description),
            "introduction": content.get("introduction", f"Free {tool_name} - {description}"),
            "usage_steps": content.get("usage_steps", []),
            "pro_tips": content.get("pro_tips", []),
            "faq": content.get("faq", []),
            "conclusion": content.get("conclusion", f"Start using our free {tool_name} today!"),
            "keywords": content.get("keywords", [tool_name]),
            "related_tools": content.get("related_tools", []),
            "affiliate_links": content.get("affiliate_links", []),
            "structured_data": content.get("structured_data", {}),
            "seo": content.get("seo", {}),
            "category_tools": self.categories.get(category, [])[:8],
            "all_categories": list(self.categories.keys()),
            "generated_at": datetime.utcnow().isoformat(),
            "year": datetime.utcnow().year,
        }

        # Render page
        template = self.template_env.get_template("tool_page.html")
        html_content = template.render(**page_data)

        # Write to file
        index_path = f"{page_dir}/index.html"
        with open(index_path, "w", encoding="utf-8") as f:
            f.write(html_content)

        logger.info(f"Generated tool page: {slug} -> {index_path}")
        return {"path": index_path, "slug": slug, "size_bytes": len(html_content)}

    async def generate_category_pages(self) -> Dict[str, Any]:
        """Generate landing pages for each tool category."""
        results = []
        for category_name, tools in self.categories.items():
            cat_slug = category_name.lower().replace(" ", "-").replace("&", "and")

            cat_dir = f"{self.generated_dir}/categories/{cat_slug}"
            os.makedirs(cat_dir, exist_ok=True)

            page_data = {
                "site_name": "ZeusTark",
                "domain": self.settings.domain,
                "category_name": category_name,
                "category_slug": cat_slug,
                "tools": tools,
                "tool_count": len(tools),
                "description": f"Free AI {category_name} Tools - Generate content, boost productivity, and grow your business",
                "all_categories": list(self.categories.keys()),
                "year": datetime.utcnow().year,
                "generated_at": datetime.utcnow().isoformat(),
            }

            template = self.template_env.get_template("category_page.html")
            html_content = template.render(**page_data)

            index_path = f"{cat_dir}/index.html"
            with open(index_path, "w", encoding="utf-8") as f:
                f.write(html_content)

            results.append({"category": category_name, "path": index_path})
            logger.info(f"Generated category page: {category_name}")

        return {"success": True, "categories_generated": len(results), "results": results}

    def get_tool_page_path(self, slug: str) -> Optional[str]:
        """Get the path to a generated tool page."""
        path = f"{self.generated_dir}/tools/{slug}/index.html"
        return path if os.path.exists(path) else None

    def get_category_page_path(self, category_slug: str) -> Optional[str]:
        """Get the path to a generated category page."""
        path = f"{self.generated_dir}/categories/{category_slug}/index.html"
        return path if os.path.exists(path) else None
