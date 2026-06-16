"""
ZeusTark - Structured Data Generator
Generates JSON-LD structured data for rich snippets and SEO.
"""

import json
import logging
import os
from datetime import datetime
from typing import Any, Dict, List

logger = logging.getLogger(__name__)


class StructuredDataGenerator:
    """Generates JSON-LD structured data for all pages."""

    SCHEMA_ORG = "https://schema.org"

    def __init__(self, settings):
        self.settings = settings
        self.output_dir = settings.generated_pages_dir

    def generate_website_schema(self) -> Dict[str, Any]:
        """Generate WebSite schema for the main site."""
        return {
            "@context": self.SCHEMA_ORG,
            "@type": "WebSite",
            "name": "ZeusTark",
            "description": "Free AI-powered tools for content creation, SEO, marketing, and more",
            "url": f"https://{self.settings.domain}",
            "potentialAction": {
                "@type": "SearchAction",
                "target": f"https://{self.settings.domain}/search?q={{search_term_string}}",
                "query-input": "required name=search_term_string"
            }
        }

    def generate_organization_schema(self) -> Dict[str, Any]:
        """Generate Organization schema."""
        return {
            "@context": self.SCHEMA_ORG,
            "@type": "Organization",
            "name": "ZeusTark",
            "description": "AI-powered productivity tools platform",
            "url": f"https://{self.settings.domain}",
        }

    def generate_tool_schema(self, slug: str, name: str, description: str, category: str) -> Dict[str, Any]:
        """Generate SoftwareApplication schema for a tool page."""
        return {
            "@context": self.SCHEMA_ORG,
            "@type": "SoftwareApplication",
            "name": name,
            "description": description,
            "applicationCategory": "UtilityApplication",
            "operatingSystem": "Web",
            "browserRequirements": "Requires JavaScript",
            "offers": {
                "@type": "Offer",
                "price": "0",
                "priceCurrency": "USD"
            },
            "author": {
                "@type": "Organization",
                "name": "ZeusTark"
            },
            "mainEntityOfPage": {
                "@type": "WebPage",
                "@id": f"https://{self.settings.domain}/tools/{slug}/"
            },
            "datePublished": datetime.utcnow().strftime("%Y-%m-%d"),
        }

    def generate_breadcrumb_schema(self, items: List[Dict[str, str]]) -> Dict[str, Any]:
        """Generate BreadcrumbList schema."""
        breadcrumbs = []
        for i, item in enumerate(items):
            breadcrumbs.append({
                "@type": "ListItem",
                "position": i + 1,
                "name": item["name"],
                "item": item.get("url")
            })

        return {
            "@context": self.SCHEMA_ORG,
            "@type": "BreadcrumbList",
            "itemListElement": breadcrumbs,
        }

    def generate_faq_schema(self, faqs: List[Dict[str, str]]) -> Dict[str, Any]:
        """Generate FAQPage schema."""
        main_entity = []
        for faq in faqs:
            main_entity.append({
                "@type": "Question",
                "name": faq["question"],
                "acceptedAnswer": {
                    "@type": "Answer",
                    "text": faq["answer"]
                }
            })

        return {
            "@context": self.SCHEMA_ORG,
            "@type": "FAQPage",
            "mainEntity": main_entity,
        }

    def generate_all(self) -> Dict[str, Any]:
        """Generate all structured data files."""
        os.makedirs(f"{self.output_dir}/structured-data", exist_ok=True)

        schemas = {
            "website": self.generate_website_schema(),
            "organization": self.generate_organization_schema(),
        }

        # Write individual schema files
        for name, schema in schemas.items():
            path = f"{self.output_dir}/structured-data/{name}.json"
            with open(path, "w") as f:
                json.dump(schema, f, indent=2)

        # Generate tool schemas
        tool_slugs = [
            "ai-title-generator", "ai-meta-description-generator", "ai-product-description-generator",
            "ai-blog-outline-generator", "ai-email-subject-generator", "ai-youtube-description-generator",
        ]

        for slug in tool_slugs:
            schema = self.generate_tool_schema(
                slug=slug,
                name=slug.replace("-", " ").title(),
                description=f"Free AI {slug.replace('-', ' ')} tool",
                category="AI Tools"
            )
            path = f"{self.output_dir}/structured-data/{slug}.json"
            with open(path, "w") as f:
                json.dump(schema, f, indent=2)

        # Generate breadcrumb schemas for tool pages
        for slug in tool_slugs:
            breadcrumb = self.generate_breadcrumb_schema([
                {"name": "Home", "url": f"https://{self.settings.domain}/"},
                {"name": "Tools", "url": f"https://{self.settings.domain}/tools/"},
                {"name": slug.replace("-", " ").title()},
            ])
            path = f"{self.output_dir}/structured-data/breadcrumb-{slug}.json"
            with open(path, "w") as f:
                json.dump(breadcrumb, f, indent=2)

        count = len(schemas) + len(tool_slugs) * 2
        logger.info(f"Generated {count} structured data files")
        return {"success": True, "schemas_generated": count}
