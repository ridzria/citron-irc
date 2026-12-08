#!/usr/bin/env python3
"""Adds a release to site/appcast.xml (Citron's Sparkle update feed).

    scripts/update-appcast.py VERSION BUILD DMG_URL SIGNATURE LENGTH NOTES_MD

SIGNATURE and LENGTH come from Sparkle's sign_update. NOTES_MD is the
release's section of CHANGELOG.md; it's shown in Sparkle's update window.
If the notes contain "**Critical update**", the item is marked critical
(Sparkle presents it more urgently and without "Skip This Version").
"""
import html
import re
import sys
from email.utils import formatdate
from pathlib import Path

APPCAST = Path(__file__).resolve().parent.parent / "site" / "appcast.xml"
MINIMUM_SYSTEM = "26.0"


def markdown_to_html(text: str) -> str:
    """Just enough Markdown for CHANGELOG sections: headings, lists, bold, code."""
    out, in_list = [], False
    for line in text.splitlines():
        line = line.rstrip()
        item = re.match(r"^[-*] (.*)", line)
        if in_list and not item:
            out.append("</ul>")
            in_list = False
        if not line:
            continue
        body = html.escape(item.group(1) if item else line.lstrip("# "))
        body = re.sub(r"\*\*(.+?)\*\*", r"<b>\1</b>", body)
        body = re.sub(r"`(.+?)`", r"<code>\1</code>", body)
        if item:
            if not in_list:
                out.append("<ul>")
                in_list = True
            out.append(f"<li>{body}</li>")
        elif line.startswith("#"):
            out.append(f"<h3>{body}</h3>")
        else:
            out.append(f"<p>{body}</p>")
    if in_list:
        out.append("</ul>")
    return "\n".join(out)


def replace_notes(version: str, notes_path: str) -> None:
    """--notes-only VERSION NOTES_MD: rewrite the notes of an existing item."""
    notes = Path(notes_path).read_text(encoding="utf-8")
    feed = APPCAST.read_text(encoding="utf-8")
    pattern = re.compile(
        r"(<title>Citron " + re.escape(version) + r"</title>.*?<description><!\[CDATA\[\n).*?(\n      \]\]></description>)",
        re.S,
    )
    feed, count = pattern.subn(lambda m: m.group(1) + markdown_to_html(notes) + m.group(2), feed, count=1)
    if count != 1:
        sys.exit(f"appcast.xml: no item for Citron {version}")
    APPCAST.write_text(feed, encoding="utf-8")
    print(f"Replaced the notes of Citron {version}")


def main() -> None:
    if sys.argv[1:2] == ["--notes-only"]:
        replace_notes(sys.argv[2], sys.argv[3])
        return
    version, build, url, signature, length, notes_path = sys.argv[1:7]
    notes = Path(notes_path).read_text(encoding="utf-8")
    critical = "<sparkle:criticalUpdate></sparkle:criticalUpdate>\n      " if "**Critical update**" in notes else ""
    item = f"""    <item>
      <title>Citron {html.escape(version)}</title>
      <pubDate>{formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{html.escape(build)}</sparkle:version>
      <sparkle:shortVersionString>{html.escape(version)}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>{MINIMUM_SYSTEM}</sparkle:minimumSystemVersion>
      {critical}<description><![CDATA[
{markdown_to_html(notes)}
      ]]></description>
      <enclosure url="{html.escape(url)}" length="{html.escape(length)}" type="application/octet-stream" sparkle:edSignature="{html.escape(signature)}"/>
    </item>
"""
    feed = APPCAST.read_text(encoding="utf-8")
    marker = "    <language>en</language>\n"
    if marker not in feed:
        sys.exit("appcast.xml: <language> line not found")
    # Newest first, right after the channel header.
    APPCAST.write_text(feed.replace(marker, marker + item, 1), encoding="utf-8")
    print(f"Added Citron {version} (build {build}) to {APPCAST}")


if __name__ == "__main__":
    main()
