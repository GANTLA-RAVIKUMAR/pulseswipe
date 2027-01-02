"""Finishes the built site: a page per story, and versions on big files.

WhatsApp, Instagram, Telegram and the like read a link's photo and headline
from its HTML and never run the app. Each page is the app's own index.html
with the story's details in the head, so opening it starts the app on that
story. Runs in .github/workflows/deploy-web.yml with the publishable key:
drafts are invisible to it.

Usage: python automation/story_pages.py build/web
"""

import hashlib
import html
import json
import os
import pathlib
import re
import sys
import time

import requests

SITE = "https://instanews.live"
MAX_PAGES = 10000  # Older links still open through 404.html, without a photo.
STORED_PHOTO = re.compile(r"(/news-media/newsroom/[0-9a-f]+)\.webp$")


def fetch_stories(url, key):
    rows = []
    while len(rows) < MAX_PAGES:
        for attempt in range(4):
            try:
                resp = requests.get(
                    f"{url.rstrip('/')}/rest/v1/news_cards",
                    params={
                        "select": "id,headline,summary,image_url,created_at,author_name",
                        "archived_at": "is.null",
                        "order": "added_at.desc,id",
                        "limit": "1000",
                        "offset": str(len(rows)),
                    },
                    headers={"apikey": key},
                    timeout=30,
                )
                resp.raise_for_status()
                break
            except requests.RequestException:
                if attempt == 3:
                    raise
                time.sleep(5 * (attempt + 1))
        page = resp.json()
        rows += page
        if len(page) < 1000:
            break
    return rows


def preview_photo(image_url):
    """The JPEG that run_newsroom.store_photo keeps beside each photo."""
    return STORED_PHOTO.sub(r"\1-share.jpg", image_url) if image_url else None


def shorten(text, limit=200):
    text = " ".join(text.split())
    return text if len(text) <= limit else text[:limit].rsplit(" ", 1)[0] + "…"


def swap(page, pattern, new):
    page, count = re.subn(pattern, lambda _: new, page, count=1, flags=re.S)
    if count != 1:
        raise ValueError(f"web/index.html no longer contains {pattern}")
    return page


def story_page(template, story):
    link = f"{SITE}/news/{story['id']}"
    photo = preview_photo(story.get("image_url"))
    title = html.escape(story["headline"])
    about = html.escape(shorten(story["summary"]))
    image = html.escape(photo or f"{SITE}/icons/Icon-512.png")
    data = {
        "@context": "https://schema.org",
        "@type": "NewsArticle",
        "headline": story["headline"],
        "description": shorten(story["summary"]),
        "datePublished": story["created_at"],
        "image": [photo] if photo else [],
        "mainEntityOfPage": link,
        "publisher": {"@type": "Organization", "name": "InstaNews", "url": SITE},
    }
    size = (
        '  <meta property="og:image:width" content="840">\n'
        '  <meta property="og:image:height" content="441">\n'
        if photo and photo.endswith("-share.jpg")
        else ""
    )
    head = (
        f'<link rel="canonical" href="{link}">\n'
        f'  <meta property="og:site_name" content="InstaNews">\n'
        f'  <meta property="og:type" content="article">\n'
        f'  <meta property="og:title" content="{title}">\n'
        f'  <meta property="og:description" content="{about}">\n'
        f'  <meta property="og:url" content="{link}">\n'
        f'  <meta property="og:image" content="{image}">\n{size}'
        f'  <meta name="twitter:card" content="{"summary_large_image" if photo else "summary"}">\n'
        f'  <meta name="twitter:title" content="{title}">\n'
        f'  <meta name="twitter:description" content="{about}">\n'
        f'  <meta name="twitter:image" content="{image}">\n'
        f'  <script type="application/ld+json">{json.dumps(data).replace("<", chr(92) + "u003c")}</script>\n\n  '
    )
    page = swap(template, r"<!-- Open Graph / Twitter Card previews -->.*?(?=<!-- iOS meta tags)", head)
    page = swap(page, r'<meta name="description"[^>]*>', f'<meta name="description" content="{about}">')
    page = swap(page, r"<title>.*?</title>", f"<title>{title} | InstaNews</title>")
    return swap(
        page,
        r"<body>",
        f"<body>\n  <noscript><h1>{title}</h1><p>{html.escape(story['summary'])}</p></noscript>",
    )


def add_versions(site):
    """Puts a file's fingerprint in its address, for web/app-sw.js."""
    for name, users in (
        ("main.dart.js", ("index.html", "flutter_bootstrap.js")),
        ("splash.webp", ("index.html",)),
    ):
        version = hashlib.sha256((site / name).read_bytes()).hexdigest()[:16]
        for user in users:
            text = (site / user).read_text(encoding="utf-8")
            if f'"{name}"' not in text:
                raise ValueError(f"{user} no longer mentions {name}")
            (site / user).write_text(text.replace(f'"{name}"', f'"{name}?v={version}"'), encoding="utf-8")


def main():
    site = pathlib.Path(sys.argv[1])
    add_versions(site)
    url, key = os.environ.get("SUPABASE_URL"), os.environ.get("SUPABASE_PUBLISHABLE_KEY")
    if not url or not key:
        print("Supabase is not configured: no story pages.")
        return
    template = (site / "index.html").read_text(encoding="utf-8")
    folder = site / "news"
    folder.mkdir(exist_ok=True)
    stories = [s for s in fetch_stories(url, key) if re.fullmatch(r"[\w-]+", s["id"])]
    for story in stories:
        (folder / f"{story['id']}.html").write_text(story_page(template, story), encoding="utf-8")
    links = "".join(f"<url><loc>{SITE}/news/{s['id']}</loc></url>\n" for s in stories)
    (site / "sitemap.xml").write_text(
        '<?xml version="1.0" encoding="UTF-8"?>\n'
        '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">\n'
        f"<url><loc>{SITE}/</loc></url>\n{links}</urlset>\n",
        encoding="utf-8",
    )
    print(f"{len(stories)} story pages")


if __name__ == "__main__":
    main()
