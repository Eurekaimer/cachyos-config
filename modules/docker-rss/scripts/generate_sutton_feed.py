#!/usr/bin/env python3
"""Generate a clean RSS 2.0 feed for Rich Sutton's 'Incomplete Ideas (blog)'
from http://www.incompleteideas.net/ (which has no native RSS feed).
Uses only Python stdlib; writes atomically; safe for systemd --user timer.
"""
import datetime
import email.utils
import html as html_mod
import os
import re
import sys
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
from html.parser import HTMLParser

BASE_URL = "http://www.incompleteideas.net/"
OUT_PATH = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "custom-feeds", "rich-sutton.xml")
PROXY_URL = os.environ.get("HTTP_PROXY") or os.environ.get("http_proxy") or "http://127.0.0.1:7897"


def build_opener():
    handlers = []
    if PROXY_URL:
        handlers.append(urllib.request.ProxyHandler({"http": PROXY_URL, "https": PROXY_URL}))
    opener = urllib.request.build_opener(*handlers)
    opener.addheaders = [("User-Agent", "Mozilla/5.0 (X11; Linux x86_64) PersonalRSS/1.0")]
    return opener


def fetch_url(opener, url, timeout=15):
    with opener.open(url, timeout=timeout) as resp:
        raw = resp.read()
        last_mod = resp.headers.get("Last-Modified")
        ctype = resp.headers.get("Content-Type", "")
    charset = "utf-8"
    m = re.search(r"charset=([^\s;]+)", ctype, re.I)
    if m:
        charset = m.group(1).strip('"\'')
    try:
        text = raw.decode(charset)
    except Exception:
        text = raw.decode("cp1252", errors="replace")
    return text, last_mod


def parse_date(text, last_mod_header):
    # Match M/D/YYYY or M/D/YY
    m = re.search(r"\b(\d{1,2})/(\d{1,2})/(\d{2,4})\b", text)
    if m:
        mo, dy, yr = int(m.group(1)), int(m.group(2)), int(m.group(3))
        if yr < 100:
            yr += 2000 if yr < 50 else 1900
        try:
            return datetime.datetime(yr, mo, dy, 12, 0, 0, tzinfo=datetime.timezone.utc)
        except ValueError:
            pass
    # Match bare 4-digit year (2000-2035)
    m = re.search(r"\b(20[0-3]\d)\b", text)
    if m:
        return datetime.datetime(int(m.group(1)), 6, 1, 12, 0, 0, tzinfo=datetime.timezone.utc)
    if last_mod_header:
        try:
            dt = email.utils.parsedate_to_datetime(last_mod_header)
            if dt.tzinfo is None:
                dt = dt.replace(tzinfo=datetime.timezone.utc)
            return dt
        except Exception:
            pass
    return datetime.datetime(2020, 1, 1, 0, 0, 0, tzinfo=datetime.timezone.utc)


class SimpleTextExtractor(HTMLParser):
    def __init__(self):
        super().__init__()
        self.skip = 0
        self.chunks = []

    def handle_starttag(self, tag, attrs):
        t = tag.lower()
        if t in ("script", "style", "head", "title"):
            self.skip += 1
        elif t in ("p", "br", "div", "li", "h1", "h2", "h3", "blockquote"):
            self.chunks.append("\n")

    def handle_endtag(self, tag):
        t = tag.lower()
        if t in ("script", "style", "head", "title") and self.skip > 0:
            self.skip -= 1
        elif t in ("p", "div", "li", "h1", "h2", "h3", "blockquote"):
            self.chunks.append("\n")

    def handle_data(self, data):
        if self.skip == 0:
            self.chunks.append(data)

    def get_paragraphs(self):
        raw = "".join(self.chunks)
        lines = [re.sub(r"\s+", " ", ln).strip() for ln in raw.splitlines()]
        paras = [ln for ln in lines if ln]
        return paras


def extract_essay_html(opener, url):
    parsed = urllib.parse.urlparse(url)
    if "incompleteideas.net" not in parsed.netloc.lower() or not parsed.path.lower().endswith((".html", ".htm")):
        return None, None
    try:
        page_html, last_mod = fetch_url(opener, url, timeout=12)
    except Exception:
        return None, None
    parser = SimpleTextExtractor()
    parser.feed(page_html)
    paras = parser.get_paragraphs()
    if not paras:
        return None, last_mod
    html_body = "".join(f"<p>{html_mod.escape(p)}</p>" for p in paras)
    return html_body, last_mod


def main():
    opener = build_opener()
    home_html, _ = fetch_url(opener, BASE_URL, timeout=15)

    # Locate the 'Incomplete Ideas (blog)' section's <ul>...</ul>
    m = re.search(r"Incomplete Ideas\s*\(blog\).*?<ul[^>]*>(.*?)</ul>", home_html, re.I | re.S)
    if not m:
        raise RuntimeError("Could not locate 'Incomplete Ideas (blog)' section on incompleteideas.net")
    ul_html = m.group(1)

    items = []
    seen = set()
    for li_m in re.finditer(r"<li[^>]*>(.*?)</li>", ul_html, re.I | re.S):
        li = li_m.group(1)
        a_m = re.search(r'<a[^>]+href=["\']([^"\']+)["\'][^>]*>(.*?)</a>', li, re.I | re.S)
        if not a_m:
            continue
        href = a_m.group(1).strip()
        title = re.sub(r"<[^>]+>", "", a_m.group(2))
        title = html_mod.unescape(re.sub(r"\s+", " ", title)).strip()
        if not title:
            continue
        url = urllib.parse.urljoin(BASE_URL, href)
        if url in seen:
            continue
        seen.add(url)

        li_text = html_mod.unescape(re.sub(r"<[^>]+>", " ", li))
        body_html, last_mod = extract_essay_html(opener, url)
        pub_dt = parse_date(li_text, last_mod)
        if not body_html:
            body_html = f'<p>Rich S. Sutton — <a href="{html_mod.escape(url)}">{html_mod.escape(title)}</a></p>'
        items.append((pub_dt, title, url, body_html))

    if not items:
        raise RuntimeError("Parsed 0 essays from incompleteideas.net")

    items.sort(key=lambda x: x[0], reverse=True)

    rss = ET.Element("rss", version="2.0")
    ch = ET.SubElement(rss, "channel")
    ET.SubElement(ch, "title").text = "Rich S. Sutton · Incomplete Ideas"
    ET.SubElement(ch, "link").text = BASE_URL
    ET.SubElement(ch, "description").text = "Incomplete Ideas (blog) essays by Richard S. Sutton"
    ET.SubElement(ch, "lastBuildDate").text = email.utils.format_datetime(datetime.datetime.now(datetime.timezone.utc))

    for pub_dt, title, url, body_html in items:
        it = ET.SubElement(ch, "item")
        ET.SubElement(it, "title").text = title
        ET.SubElement(it, "link").text = url
        ET.SubElement(it, "guid", isPermaLink="true").text = url
        ET.SubElement(it, "pubDate").text = email.utils.format_datetime(pub_dt)
        ET.SubElement(it, "description").text = body_html

    os.makedirs(os.path.dirname(OUT_PATH), exist_ok=True)
    tmp_path = OUT_PATH + ".tmp"
    ET.ElementTree(rss).write(tmp_path, encoding="utf-8", xml_declaration=True)
    os.replace(tmp_path, OUT_PATH)
    print(f"GENERATED {OUT_PATH}: {len(items)} essays (latest: {items[0][0].strftime('%Y-%m-%d')} - {items[0][1]})")


if __name__ == "__main__":
    main()
