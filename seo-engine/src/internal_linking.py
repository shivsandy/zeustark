"""
ZeusTark - Internal Link Generator
Generates contextual internal links between tool pages for SEO.
"""

import json
import logging
import os
import random
from typing import Any, Dict, List, Optional

logger = logging.getLogger(__name__)

# Tool slug mapping for internal links
TOOL_LINKS: Dict[str, List[str]] = {
    "ai-title-generator": ["ai-meta-description-generator", "ai-keyword-generator", "ai-blog-outline-generator"],
    "ai-meta-description-generator": ["ai-seo-title-tag-generator", "ai-keyword-generator", "ai-title-generator"],
    "ai-product-description-generator": ["ai-sales-page-generator", "ai-call-to-action-generator", "ai-ad-copy-generator"],
    "ai-blog-outline-generator": ["ai-title-generator", "ai-seo-content-brief-generator", "ai-keyword-generator"],
    "ai-email-subject-generator": ["ai-email-newsletter-generator", "ai-call-to-action-generator", "ai-landing-page-copy-generator"],
    "ai-keyword-generator": ["ai-seo-title-tag-generator", "ai-meta-description-generator", "ai-alt-text-generator"],
    "ai-business-name-generator": ["ai-product-name-generator", "ai-brand-name-generator", "ai-slogan-generator"],
    "ai-social-media-caption-generator": ["ai-instagram-bio-generator", "ai-twitter-bio-generator", "ai-linkedin-headline-generator"],
}


class InternalLinkGenerator:
    """Generates contextual internal links between tool pages."""

    def __init__(self, settings):
        self.settings = settings
        self.output_dir = settings.generated_pages_dir
        self.link_network = TOOL_LINKS

    def get_related_tools(self, current_slug: str, max_links: int = 6) -> List[Dict[str, str]]:
        """Get related tool links for a given tool slug."""
        direct_links = self.link_network.get(current_slug, [])
        related = []

        for slug in direct_links[:max_links]:
            related.append({
                "title": slug.replace("-", " ").title(),
                "slug": slug,
                "url": f"/tools/{slug}/",
                "description": f"Free {slug.replace('-', ' ')} tool",
            })

        return related

    def get_sidebar_links(self, current_category: str) -> List[Dict[str, str]]:
        """Get sidebar navigation links for tools in the same category."""
        category_tools = {
            "content-writing": ["ai-title-generator", "ai-blog-outline-generator"],
            "seo": ["ai-meta-description-generator", "ai-keyword-generator", "ai-seo-title-tag-generator"],
            "marketing": ["ai-email-subject-generator", "ai-landing-page-copy-generator", "ai-ad-copy-generator"],
            "social-media": ["ai-social-media-caption-generator", "ai-instagram-bio-generator"],
        }

        tools = category_tools.get(current_category, [])
        return [
            {
                "title": slug.replace("-", " ").title(),
                "slug": slug,
                "url": f"/tools/{slug}/",
            }
            for slug in tools
        ]

    def generate_all(self) -> Dict[str, Any]:
        """Generate internal link data files for all tools."""
        os.makedirs(f"{self.output_dir}/links", exist_ok=True)

        results = []
        for slug in TOOL_LINKS:
            links = self.get_related_tools(slug)
            link_data = {
                "source": slug,
                "links": links,
                "total_links": len(links),
            }
            path = f"{self.output_dir}/links/{slug}.json"
            with open(path, "w") as f:
                json.dump(link_data, f, indent=2)
            results.append({"slug": slug, "links_count": len(links)})

        logger.info(f"Generated internal links for {len(results)} tools")
        return {"success": True, "tools": results, "total_links": sum(r["links_count"] for r in results)}
