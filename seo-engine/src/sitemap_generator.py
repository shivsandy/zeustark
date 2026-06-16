"""
ZeusTark - Sitemap Generator
Generates XML sitemaps for all generated pages.
"""

import logging
import os
from datetime import datetime
from typing import List, Optional
from xml.etree.ElementTree import Element, SubElement, tostring
from xml.dom import minidom

logger = logging.getLogger(__name__)

# Tool slugs
TOOL_SLUGS = [
    "ai-title-generator", "ai-meta-description-generator", "ai-product-description-generator",
    "ai-blog-outline-generator", "ai-email-subject-generator", "ai-youtube-description-generator",
    "ai-hashtag-generator", "ai-keyword-generator", "ai-business-name-generator",
    "ai-social-media-caption-generator", "ai-landing-page-copy-generator", "ai-ad-copy-generator",
    "ai-cta-generator", "ai-email-newsletter-generator", "ai-sales-page-generator",
    "ai-press-release-generator", "ai-value-proposition-generator", "ai-customer-avatar-generator",
    "ai-swot-analysis-generator", "ai-marketing-funnel-generator", "ai-seo-title-tag-generator",
    "ai-seo-content-brief-generator", "ai-internal-link-suggester", "ai-schema-markup-generator",
    "ai-alt-text-generator",
]

CATEGORY_SLUGS = [
    "content-writing", "seo", "e-commerce", "marketing", "video",
    "social-media", "business", "pr",
]


class SitemapGenerator:
    """Generates XML sitemaps and sitemap indexes for SEO."""

    def __init__(self, settings):
        self.settings = settings
        self.output_dir = settings.generated_pages_dir

    def generate_sitemap(self) -> dict:
        """Generate the main sitemap.xml with all tool and category pages."""
        os.makedirs(self.output_dir, exist_ok=True)
        now = datetime.utcnow()
        today = now.strftime("%Y-%m-%d")

        urlset = Element("urlset")
        urlset.set("xmlns", "http://www.sitemaps.org/schemas/sitemap/0.9")
        urlset.set("xmlns:xhtml", "http://www.w3.org/1999/xhtml")
        urlset.set("xmlns:image", "http://www.google.com/schemas/sitemap-image/1.1")

        # Homepage
        self._add_url(urlset, f"https://{self.settings.domain}/", today, "1.0", "daily")

        # Tool pages
        for slug in TOOL_SLUGS:
            self._add_url(
                urlset,
                f"https://{self.settings.domain}/tools/{slug}/",
                today, "0.9", "weekly"
            )

        # Category pages
        for slug in CATEGORY_SLUGS:
            self._add_url(
                urlset,
                f"https://{self.settings.domain}/categories/{slug}/",
                today, "0.8", "weekly"
            )

        # Write sitemap
        xml_str = minidom.parseString(tostring(urlset, encoding="unicode")).toprettyxml(indent="  ")
        sitemap_path = f"{self.output_dir}/sitemap.xml"
        with open(sitemap_path, "w", encoding="utf-8") as f:
            f.write(xml_str)

        logger.info(f"Generated sitemap with {len(urlset)} URLs -> {sitemap_path}")
        return {
            "path": sitemap_path,
            "url_count": len(urlset),
            "generated_at": now.isoformat(),
        }

    def _add_url(self, parent: Element, loc: str, lastmod: str, priority: str, changefreq: str):
        """Add a URL entry to the sitemap."""
        url = SubElement(parent, "url")
        loc_elem = SubElement(url, "loc")
        loc_elem.text = loc
        lastmod_elem = SubElement(url, "lastmod")
        lastmod_elem.text = lastmod
        changefreq_elem = SubElement(url, "changefreq")
        changefreq_elem.text = changefreq
        priority_elem = SubElement(url, "priority")
        priority_elem.text = priority
