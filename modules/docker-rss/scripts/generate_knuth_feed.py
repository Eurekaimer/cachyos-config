#!/usr/bin/env python3
"""Generate a clean RSS 2.0 feed for Donald E. Knuth's Recent News page
(https://www-cs-faculty.stanford.edu/~knuth/news.html).
Uses only Python stdlib; writes atomically; safe for systemd --user timer.
"""
import datetime
import email.utils
import hashlib
import html as html_mod
import os
import re
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET

BASE_URL = "https://www-cs-faculty.stanford.edu/~knuth/news.html"
OUT_PATH = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "custom-feeds", "donald-knuth.xml")
PROXY_URL = os.environ.get("HTTP_PROXY") or os.environ.get("http_proxy") or "http://127.0.0.1:7897"


def build_opener():
    handlers = []
    if PROXY_URL:
        handlers.append(urllib.request.ProxyHandler({"http": PROXY_URL, "https": PROXY_URL}))
    opener = urllib.request.build_opener(*handlers)
    opener.addheaders = [("User-Agent", "Mozilla/5.0 (X11; Linux x86_64) PersonalRSS/1.0")]
    return opener


def resolve_links(fragment, base_url):
    def repl(m):
        attr, quote, val = m.group(1), m.group(2), m.group(3)
        if val.startswith(("http://", "https://", "mailto:", "#")):
            return m.group(0)
        return f"{attr}={quote}{urllib.parse.urljoin(base_url, val)}{quote}"
    return re.sub(r'\b(href|src)=(["\'])([^"\']+)\2', repl, fragment, flags=re.I)


def infer_date(title, body, idx, total):
    text = title + " " + body
    months = {
        "jan": 1, "january": 1, "feb": 2, "february": 2, "mar": 3, "march": 3,
        "apr": 4, "april": 4, "may": 5, "jun": 6, "june": 6, "jul": 7, "july": 7,
        "aug": 8, "august": 8, "sep": 9, "sept": 9, "september": 9,
        "oct": 10, "october": 10, "nov": 11, "november": 11, "dec": 12, "december": 12,
    }
    m = re.search(r"\b(Jan(?:uary)?|Feb(?:ruary)?|Mar(?:ch)?|Apr(?:il)?|May|Jun(?:e)?|Jul(?:y)?|Aug(?:ust)?|Sep(?:t|tember)?|Oct(?:ober)?|Nov(?:ember)?|Dec(?:ember)?)\s+(20[12]\d)\b", text, re.I)
    if m:
        return datetime.datetime(int(m.group(2)), months[m.group(1).lower()], 15, 12, 0, 0, tzinfo=datetime.timezone.utc)
    m = re.search(r"\b(202[4-9])\b", text)
    if m:
        yr = int(m.group(1))
        # Preserve top-down relative ordering within the year
        day = max(1, min(28, 28 - idx))
        return datetime.datetime(yr, 1, day, 12, 0, 0, tzinfo=datetime.timezone.utc)
    # Default deterministic date preserving reverse-chronological page order
    base = datetime.datetime(2026, 6, 1, 12, 0, 0, tzinfo=datetime.timezone.utc)
    return base - datetime.timedelta(days=idx * 7)


def main():
    opener = build_opener()
    with opener.open(BASE_URL, timeout=15) as resp:
        page_html = resp.read().decode("utf-8", errors="replace")

    # Split at each <h2>...</h2> up to the lectures anchor or footer
    body_m = re.search(r"<body[^>]*>(.*)</body>", page_html, re.I | re.S)
    content = body_m.group(1) if body_m else page_html

    parts = re.split(r"(<h2[^>]*>.*?</h2>)", content, flags=re.I | re.S)
    entries = []
    for i in range(1, len(parts), 2):
        h2_html = parts[i]
        seg_html = parts[i + 1] if i + 1 < len(parts) else ""
        # Stop before schedule/footer <hr> if present
        seg_html = re.split(r'<a\s+name=["\']lectures["\']|<h1\b|<address\b', seg_html, maxsplit=1, flags=re.I)[0]
        title = html_mod.unescape(re.sub(r"<[^>]+>", "", h2_html))
        title = re.sub(r"\s+", " ", title).strip()
        if not title or "lecture" in title.lower():
            continue
        clean_html = resolve_links(seg_html.strip(), BASE_URL)
        plain = html_mod.unescape(re.sub(r"<[^>]+>", " ", clean_html))
        if len(plain.strip()) < 15:
            continue
        entries.append((title, clean_html, plain))

    if not entries:
        raise RuntimeError("Parsed 0 news items from Donald Knuth's news.html")

    rss = ET.Element("rss", version="2.0")
    ch = ET.SubElement(rss, "channel")
    ET.SubElement(ch, "title").text = "Donald E. Knuth · Recent News"
    ET.SubElement(ch, "link").text = BASE_URL
    ET.SubElement(ch, "description").text = "Recent News from Donald E. Knuth's Stanford Home Page"
    ET.SubElement(ch, "lastBuildDate").text = email.utils.format_datetime(datetime.datetime.now(datetime.timezone.utc))

    for idx, (title, clean_html, plain) in enumerate(entries):
        slug = hashlib.sha1(title.encode("utf-8")).hexdigest()[:10]
        link = f"{BASE_URL}#{slug}"
        pub_dt = infer_date(title, plain, idx, len(entries))
        it = ET.SubElement(ch, "item")
        ET.SubElement(it, "title").text = title
        ET.SubElement(it, "link").text = link
        ET.SubElement(it, "guid", isPermaLink="false").text = f"knuth-news-{slug}"
        ET.SubElement(it, "pubDate").text = email.utils.format_datetime(pub_dt)
        ET.SubElement(it, "description").text = clean_html

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    tmp_path = OUT_PATH + ".tmp"
    ET.ElementTree(rss).write(tmp_path, encoding="utf-8", xml_declaration=True)
    os.replace(tmp_path, OUT_PATH)
    print(f"GENERATED {OUT_PATH}: {len(entries)} items (first: {entries[0][0]})")


if __name__ == "__main__":
    main()
