"""python automation/test_story_pages.py"""

import pathlib

from story_pages import preview_photo, story_page

template = (pathlib.Path(__file__).parent.parent / "web" / "index.html").read_text(encoding="utf-8")
story = {
    "id": "auto-1",
    "headline": 'A "quoted" <b>headline</b> \\1',
    "summary": "</script><script>alert(1)</script> " + "word " * 80,
    "image_url": "https://x.supabase.co/storage/v1/object/public/news-media/newsroom/0a1b.webp",
    "created_at": "2027-01-02T00:00:00+00:00",
}
page = story_page(template, story)
assert "<script>alert" not in page
assert 'og:title" content="A &quot;quoted&quot; &lt;b&gt;headline&lt;/b&gt; \\1"' in page
assert "newsroom/0a1b-share.jpg" in page
assert page.count('property="og:title"') == page.count('property="og:image"') == 1
assert "flutter_bootstrap.js" in page
assert "Icon-512.png" in story_page(template, {**story, "image_url": None})
assert preview_photo("https://x/reader.jpg") == "https://x/reader.jpg"
print("ok")
