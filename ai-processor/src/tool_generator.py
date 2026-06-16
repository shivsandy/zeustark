"""
ZeusTark - AI Tool Generator
Generates 100+ SEO-optimized AI utility tools using OpenRouter API.
Each tool is unique, SEO-optimized, and monetized with affiliate links.
"""

import asyncio
import json
import logging
import random
from datetime import datetime
from typing import Any, Dict, List, Optional, Tuple

from src.config import settings
from src.openrouter_manager import OpenRouterManager

logger = logging.getLogger(__name__)


# ── Tool Definitions ──
# Each tool has a unique name, category, and prompt template for generation

TOOL_DEFINITIONS: List[Dict[str, str]] = [
    # ── Content Writing Tools ──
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

    # ── Marketing Tools ──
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

    # ── SEO Tools ──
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
    {"name": "AI URL Slug Generator", "category": "SEO", "slug": "ai-url-slug-generator",
     "description": "Generate clean, SEO-friendly URL slugs"},
    {"name": "AI Canonical URL Generator", "category": "SEO", "slug": "ai-canonical-url-generator",
     "description": "Prevent duplicate content issues with proper canonical URLs"},
    {"name": "AI Hreflang Tag Generator", "category": "SEO", "slug": "ai-hreflang-tag-generator",
     "description": "Generate hreflang tags for multilingual websites"},
    {"name": "AI Robots.txt Generator", "category": "SEO", "slug": "ai-robots-txt-generator",
     "description": "Create optimized robots.txt files for better crawl efficiency"},
    {"name": "AI Breadcrumb Generator", "category": "SEO", "slug": "ai-breadcrumb-generator",
     "description": "Generate breadcrumb structured data for better navigation"},

    # ── Social Media Tools ──
    {"name": "AI TikTok Caption Generator", "category": "Social Media", "slug": "ai-tiktok-caption-generator",
     "description": "Write viral TikTok captions that get views"},
    {"name": "AI Instagram Bio Generator", "category": "Social Media", "slug": "ai-instagram-bio-generator",
     "description": "Create catchy Instagram bios that attract followers"},
    {"name": "AI LinkedIn Headline Generator", "category": "Social Media", "slug": "ai-linkedin-headline-generator",
     "description": "Write professional LinkedIn headlines that get noticed"},
    {"name": "AI Twitter Bio Generator", "category": "Social Media", "slug": "ai-twitter-bio-generator",
     "description": "Generate witty Twitter bios in your brand voice"},
    {"name": "AI Facebook Post Generator", "category": "Social Media", "slug": "ai-facebook-post-generator",
     "description": "Create engaging Facebook posts that drive engagement"},
    {"name": "AI Pinterest Pin Generator", "category": "Social Media", "slug": "ai-pinterest-pin-generator",
     "description": "Generate Pinterest pins that drive traffic"},
    {"name": "AI YouTube Script Generator", "category": "Video", "slug": "ai-youtube-script-generator",
     "description": "Write engaging YouTube video scripts"},
    {"name": "AI Podcast Script Generator", "category": "Audio", "slug": "ai-podcast-script-generator",
     "description": "Create professional podcast episode scripts"},
    {"name": "AI Social Media Calendar Generator", "category": "Social Media", "slug": "ai-social-media-calendar-generator",
     "description": "Plan your social media content calendar effortlessly"},
    {"name": "AI Engagement Boost Generator", "category": "Social Media", "slug": "ai-engagement-boost-generator",
     "description": "Generate ideas to boost social media engagement"},

    # ── Creative Writing Tools ──
    {"name": "AI Story Generator", "category": "Creative Writing", "slug": "ai-story-generator",
     "description": "Write creative short stories from any prompt"},
    {"name": "AI Poem Generator", "category": "Creative Writing", "slug": "ai-poem-generator",
     "description": "Generate beautiful poems in any style"},
    {"name": "AI Character Name Generator", "category": "Creative Writing", "slug": "ai-character-name-generator",
     "description": "Create unique character names for your stories"},
    {"name": "AI Plot Twist Generator", "category": "Creative Writing", "slug": "ai-plot-twist-generator",
     "description": "Generate unexpected plot twists for your narrative"},
    {"name": "AI Dialogue Generator", "category": "Creative Writing", "slug": "ai-dialogue-generator",
     "description": "Write natural-sounding dialogue for any character"},
    {"name": "AI World Building Generator", "category": "Creative Writing", "slug": "ai-world-building-generator",
     "description": "Create rich, immersive fictional worlds"},
    {"name": "AI Fantasy Name Generator", "category": "Creative Writing", "slug": "ai-fantasy-name-generator",
     "description": "Generate fantasy names for characters, places, and items"},
    {"name": "AI Sci-Fi Idea Generator", "category": "Creative Writing", "slug": "ai-sci-fi-idea-generator",
     "description": "Spark your next sci-fi story with innovative ideas"},
    {"name": "AI Horror Story Generator", "category": "Creative Writing", "slug": "ai-horror-story-generator",
     "description": "Write spine-chilling horror stories"},
    {"name": "AI Romance Story Generator", "category": "Creative Writing", "slug": "ai-romance-story-generator",
     "description": "Create heartwarming romance stories"},

    # ── Developer Tools ──
    {"name": "AI Code Comment Generator", "category": "Developer", "slug": "ai-code-comment-generator",
     "description": "Generate comprehensive code comments and documentation"},
    {"name": "AI Regex Generator", "category": "Developer", "slug": "ai-regex-generator",
     "description": "Create regular expressions from natural language"},
    {"name": "AI SQL Query Generator", "category": "Developer", "slug": "ai-sql-query-generator",
     "description": "Write SQL queries from plain English descriptions"},
    {"name": "AI API Endpoint Generator", "category": "Developer", "slug": "ai-api-endpoint-generator",
     "description": "Design REST API endpoints with request/response schemas"},
    {"name": "AI Test Case Generator", "category": "Developer", "slug": "ai-test-case-generator",
     "description": "Generate comprehensive test cases for your code"},
    {"name": "AI Git Commit Message Generator", "category": "Developer", "slug": "ai-git-commit-generator",
     "description": "Write descriptive git commit messages automatically"},
    {"name": "AI Code Review Generator", "category": "Developer", "slug": "ai-code-review-generator",
     "description": "Get AI-powered code review suggestions"},
    {"name": "AI Dockerfile Generator", "category": "Developer", "slug": "ai-dockerfile-generator",
     "description": "Generate optimized Dockerfiles for any application"},
    {"name": "AI README Generator", "category": "Developer", "slug": "ai-readme-generator",
     "description": "Create professional README files for your projects"},
    {"name": "AI Data Model Generator", "category": "Developer", "slug": "ai-data-model-generator",
     "description": "Design database schemas from natural language descriptions"},

    # ── Business Tools ──
    {"name": "AI Business Plan Generator", "category": "Business", "slug": "ai-business-plan-generator",
     "description": "Write comprehensive business plans for funding"},
    {"name": "AI Pitch Deck Generator", "category": "Business", "slug": "ai-pitch-deck-generator",
     "description": "Create investor-ready pitch decks"},
    {"name": "AI Mission Statement Generator", "category": "Business", "slug": "ai-mission-statement-generator",
     "description": "Craft powerful mission statements for your company"},
    {"name": "AI Company Vision Generator", "category": "Business", "slug": "ai-company-vision-generator",
     "description": "Define your company's vision with clarity"},
    {"name": "AI Product Name Generator", "category": "Business", "slug": "ai-product-name-generator",
     "description": "Generate memorable product names that sell"},
    {"name": "AI Elevator Pitch Generator", "category": "Business", "slug": "ai-elevator-pitch-generator",
     "description": "Craft a compelling 30-second elevator pitch"},
    {"name": "AI Problem Statement Generator", "category": "Business", "slug": "ai-problem-statement-generator",
     "description": "Articulate problems clearly for better solutions"},
    {"name": "AI OKR Generator", "category": "Business", "slug": "ai-okr-generator",
     "description": "Set measurable OKRs aligned with company goals"},
    {"name": "AI Competitor Analysis Generator", "category": "Business", "slug": "ai-competitor-analysis-generator",
     "description": "Generate competitive analysis reports"},
    {"name": "AI Exit Strategy Generator", "category": "Business", "slug": "ai-exit-strategy-generator",
     "description": "Plan your startup exit strategy"},

    # ── Education Tools ──
    {"name": "AI Quiz Generator", "category": "Education", "slug": "ai-quiz-generator",
     "description": "Create engaging quizzes for any topic"},
    {"name": "AI Study Guide Generator", "category": "Education", "slug": "ai-study-guide-generator",
     "description": "Generate comprehensive study guides"},
    {"name": "AI Flashcard Generator", "category": "Education", "slug": "ai-flashcard-generator",
     "description": "Create effective flashcards for learning"},
    {"name": "AI Lesson Plan Generator", "category": "Education", "slug": "ai-lesson-plan-generator",
     "description": "Design structured lesson plans for teachers"},
    {"name": "AI Essay Outline Generator", "category": "Education", "slug": "ai-essay-outline-generator",
     "description": "Outline essays with clear arguments and evidence"},
    {"name": "AI Research Question Generator", "category": "Education", "slug": "ai-research-question-generator",
     "description": "Generate meaningful research questions"},
    {"name": "AI Vocabulary Builder", "category": "Education", "slug": "ai-vocabulary-builder",
     "description": "Expand your vocabulary with AI-powered learning"},
    {"name": "AI Citation Generator", "category": "Education", "slug": "ai-citation-generator",
     "description": "Generate citations in APA, MLA, and Chicago formats"},
    {"name": "AI Summary Generator", "category": "Education", "slug": "ai-summary-generator",
     "description": "Summarize any text quickly and accurately"},
    {"name": "AI Explanation Generator", "category": "Education", "slug": "ai-explanation-generator",
     "description": "Get clear, simple explanations for complex topics"},

    # ── Health & Wellness Tools ──
    {"name": "AI Workout Plan Generator", "category": "Health", "slug": "ai-workout-plan-generator",
     "description": "Generate personalized workout plans"},
    {"name": "AI Meal Plan Generator", "category": "Health", "slug": "ai-meal-plan-generator",
     "description": "Create customized meal plans for your dietary needs"},
    {"name": "AI Meditation Script Generator", "category": "Wellness", "slug": "ai-meditation-script-generator",
     "description": "Write guided meditation scripts"},
    {"name": "AI Affirmation Generator", "category": "Wellness", "slug": "ai-affirmation-generator",
     "description": "Generate positive affirmations for daily motivation"},
    {"name": "AI Journal Prompt Generator", "category": "Wellness", "slug": "ai-journal-prompt-generator",
     "description": "Get thoughtful journaling prompts"},
    {"name": "AI Sleep Story Generator", "category": "Wellness", "slug": "ai-sleep-story-generator",
     "description": "Create calming bedtime stories for better sleep"},
    {"name": "AI Gratitude Journal Generator", "category": "Wellness", "slug": "ai-gratitude-journal-generator",
     "description": "Generate gratitude journal entries"},
    {"name": "AI Progress Note Generator", "category": "Health", "slug": "ai-progress-note-generator",
     "description": "Write professional progress notes"},
    {"name": "AI Stress Relief Activity Generator", "category": "Wellness", "slug": "ai-stress-relief-generator",
     "description": "Get personalized stress relief activities"},
    {"name": "AI Habit Tracker Generator", "category": "Wellness", "slug": "ai-habit-tracker-generator",
     "description": "Design effective habit tracking systems"}
]


class ToolGenerator:
    """
    Generates SEO-optimized AI tool pages using the OpenRouter API.
    Each tool page includes unique content, structured data, and affiliate monetization.
    """

    def __init__(self, openrouter: OpenRouterManager):
        self.openrouter = openrouter
        self.generated_tools: Dict[str, Dict[str, Any]] = {}

    def get_tool_by_slug(self, slug: str) -> Optional[Dict[str, str]]:
        """Find a tool definition by its slug."""
        for tool in TOOL_DEFINITIONS:
            if tool["slug"] == slug:
                return tool
        return None

    def get_tools_by_category(self, category: str) -> List[Dict[str, str]]:
        """Get all tool definitions in a category."""
        return [t for t in TOOL_DEFINITIONS if t["category"] == category]

    def get_all_categories(self) -> List[str]:
        """Get all unique tool categories."""
        return list(dict.fromkeys(t["category"] for t in TOOL_DEFINITIONS))

    async def generate_tool_content(self, tool: Dict[str, str]) -> Dict[str, Any]:
        """
        Generate SEO-optimized content for a single tool.

        Args:
            tool: Tool definition dict with name, category, slug, description

        Returns:
            Dict with generated content including title, description, content, SEO metadata
        """
        logger.info(f"Generating content for tool: {tool['name']}")

        # ── Generate main content via LLM ──
        prompt = self._build_generation_prompt(tool)
        llm_response = await self.openrouter.chat_completion(
            messages=[
                {
                    "role": "system",
                    "content": (
                        "You are an expert SEO content writer and AI tool developer. "
                        "Generate unique, high-quality, SEO-optimized content in JSON format. "
                        "Include the tool description, step-by-step usage guide, pro tips, "
                        "related tools section, and FAQ. Make it comprehensive and valuable."
                    ),
                },
                {"role": "user", "content": prompt},
            ],
            temperature=0.8,
            max_tokens=2048,
        )

        # Parse LLM response
        try:
            content = self._parse_llm_response(llm_response, tool)
        except Exception as e:
            logger.error(f"Failed to parse LLM response for {tool['name']}: {e}")
            content = self._generate_fallback_content(tool)

        # ── Add SEO metadata ──
        content["seo"] = self._generate_seo_metadata(tool, content)

        # ── Add affiliate links ──
        content["affiliate_links"] = self._generate_affiliate_links(tool)

        # ── Add structured data ──
        content["structured_data"] = self._generate_structured_data(tool, content)

        # ── Cache generated content ──
        self.generated_tools[tool["slug"]] = content

        logger.info(f"Successfully generated content for: {tool['name']}")
        return content

    def _build_generation_prompt(self, tool: Dict[str, str]) -> str:
        """Build the prompt for generating tool content."""
        return f"""Generate comprehensive content for an AI tool called "{tool['name']}" in the category "{tool['category']}".

Tool description: {tool['description']}

Please generate the following in JSON format:
1. A compelling H1 title (SEO-optimized, include the keyword)
2. A meta description (150-160 characters, include primary keyword)
3. A brief introduction paragraph explaining what the tool does
4. A detailed step-by-step usage guide (5-7 steps)
5. 5 pro tips for getting the best results
6. 5 related tools that complement this one
7. 5 frequently asked questions with answers
8. A conclusion paragraph with a call to action
9. 5 relevant keywords (primary, secondary, long-tail)
10. Slug-friendly title variation

Format your response as valid JSON with these keys: h1_title, meta_description, introduction, usage_steps (array), pro_tips (array), related_tools (array), faq (array of objects with question/answer), conclusion, keywords (array), slug_title.
"""
    def _parse_llm_response(self, llm_response: Dict[str, Any], tool: Dict[str, str]) -> Dict[str, Any]:
        """Parse the LLM response into structured content."""
        content = llm_response.get("choices", [{}])[0].get("message", {}).get("content", "")

        # Try to extract JSON from the response
        try:
            # Find JSON block in response
            json_start = content.find("{")
            json_end = content.rfind("}") + 1
            if json_start >= 0 and json_end > json_start:
                json_str = content[json_start:json_end]
                parsed = json.loads(json_str)
                return parsed
        except (json.JSONDecodeError, ValueError) as e:
            logger.warning(f"Could not parse JSON from LLM response: {e}")

        # Fallback: return raw content
        return {
            "raw_content": content,
            "h1_title": tool["name"],
            "meta_description": tool["description"],
            "introduction": f"Use our free {tool['name'].lower()} to {tool['description'].lower()}. Get started now!",
            "keywords": [tool["name"].lower(), tool["category"].lower()],
        }

    def _generate_fallback_content(self, tool: Dict[str, str]) -> Dict[str, Any]:
        """Generate fallback content if LLM generation fails."""
        return {
            "h1_title": f"Free {tool['name']} - {tool['description']}",
            "meta_description": f"Free {tool['name']}. {tool['description']}. Generate unique content instantly with our free AI-powered {tool['category'].lower()} tool.",
            "introduction": f"Welcome to our free {tool['name'].lower()}. This powerful AI tool helps you {tool['description'].lower()}. Simply enter your requirements and let our AI do the rest. Perfect for content creators, marketers, and professionals.",
            "usage_steps": [
                "Enter your requirements in the input field below",
                "Select your preferred style and tone",
                "Click the 'Generate' button to start",
                "Review the generated content",
                "Copy, edit, and use as needed"
            ],
            "pro_tips": [
                "Be specific with your inputs for better results",
                "Try different variations to find the perfect output",
                "Use the tool alongside complementary tools",
                "Save your favorite results for later use",
                "Combine outputs for richer content"
            ],
            "related_tools": [t["name"] for t in TOOL_DEFINITIONS[:5] if t["slug"] != tool["slug"]],
            "faq": [
                {"question": f"What is the {tool['name']}?", "answer": f"The {tool['name']} is a free AI-powered tool that helps you {tool['description'].lower()}."},
                {"question": "Is this tool free to use?", "answer": "Yes, this tool is completely free to use with no usage limits."},
                {"question": "Do I need to create an account?", "answer": "No account is required. Start using the tool immediately."},
                {"question": "How accurate are the results?", "answer": "Our AI generates high-quality results based on your inputs. For best results, provide clear and specific instructions."},
                {"question": "Can I use the generated content commercially?", "answer": "Yes, all generated content can be used for commercial purposes."}
            ],
            "conclusion": f"Start using our free {tool['name'].lower()} today and transform your {tool['category'].lower()} workflow. Generate professional, SEO-optimized content in seconds.",
            "keywords": [tool["name"].lower(), tool["category"].lower(), "free AI tool", "online generator"],
        }

    def _generate_seo_metadata(self, tool: Dict[str, str], content: Dict[str, Any]) -> Dict[str, Any]:
        """Generate SEO metadata for the tool page."""
        return {
            "title": content.get("h1_title", tool["name"]),
            "meta_description": content.get("meta_description", tool["description"]),
            "canonical_url": f"https://{settings.domain}/tools/{tool['slug']}/",
            "og_title": f"{tool['name']} - Free AI Tool",
            "og_description": tool["description"],
            "og_type": "website",
            "twitter_card": "summary_large_image",
            "robots": "index, follow",
            "keywords": ", ".join(content.get("keywords", [tool["name"].lower()])),
            "language": "en",
        }

    def _generate_structured_data(self, tool: Dict[str, str], content: Dict[str, Any]) -> Dict[str, Any]:
        """Generate JSON-LD structured data for the tool page."""
        return {
            "@context": "https://schema.org",
            "@type": "SoftwareApplication",
            "name": tool["name"],
            "description": tool["description"],
            "applicationCategory": "UtilityApplication",
            "operatingSystem": "Web",
            "browserRequirements": "JavaScript enabled",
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
                "@id": f"https://{settings.domain}/tools/{tool['slug']}/"
            }
        }

    def _generate_affiliate_links(self, tool: Dict[str, str]) -> List[Dict[str, str]]:
        """Generate contextual affiliate links for monetization."""
        links = []

        if settings.amazon_affiliate_id:
            links.append({
                "text": "Shop AI Tools on Amazon",
                "url": f"https://www.amazon.com/s?k=AI+tools+{tool['category'].lower().replace(' ', '+')}&tag={settings.amazon_affiliate_id}",
            })

        links.append({
            "text": "Try Advanced AI Writing Tools",
            "url": "https://openrouter.ai/models?utm_source=zeustark",
        })

        return links

    async def generate_all_tools(self) -> Dict[str, Dict[str, Any]]:
        """Generate content for all tool definitions."""
        logger.info(f"Starting generation of {len(TOOL_DEFINITIONS)} tools...")

        # Process tools in batches to respect rate limits
        batch_size = settings.tools_per_batch
        for i in range(0, len(TOOL_DEFINITIONS), batch_size):
            batch = TOOL_DEFINITIONS[i:i + batch_size]
            tasks = [self.generate_tool_content(tool) for tool in batch]
            await asyncio.gather(*tasks)
            logger.info(f"Generated batch {i // batch_size + 1}/{(len(TOOL_DEFINITIONS) + batch_size - 1) // batch_size}")

            # Rate limit between batches
            if i + batch_size < len(TOOL_DEFINITIONS):
                await asyncio.sleep(5)

        logger.info(f"Successfully generated {len(self.generated_tools)} tools")
        return self.generated_tools

    def get_tool_content(self, slug: str) -> Optional[Dict[str, Any]]:
        """Get cached content for a specific tool."""
        return self.generated_tools.get(slug)

    def get_all_generated_tools(self) -> Dict[str, Dict[str, Any]]:
        """Get all generated tool content."""
        return self.generated_tools
