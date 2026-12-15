#!/usr/bin/env python3
"""Builds the bundled Bible and verse lists for Verse Drop.

Verse text is never written by hand or by a model. It comes from two
independent public-domain King James Version files, and a verse is only
playable when both copies agree word for word.

Usage:
  python3 -I tools/build_bible.py <thiagobodruk en_kjv.json> <scrollmapper KJV.json> <out dir>

Sources:
  https://raw.githubusercontent.com/thiagobodruk/bible/master/json/en_kjv.json
  https://raw.githubusercontent.com/scrollmapper/bible_databases/master/formats/json/KJV.json
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def words(text):
    """Lowercase letter-only words, used to compare the two copies."""
    text = text.replace("’", "").replace("æ", "e").replace("Æ", "E")
    return re.sub(r"[^A-Za-z]+", " ", text).lower().split()


def agrees(text, other):
    """True when both copies have the same words. The second copy puts psalm
    titles ("A Psalm of David.") and Hebrew letters before some verses, so the
    primary text may match the end of the second copy's text."""
    a, b = words(text), words(other)
    if not a:
        return False
    return a == b or (len(b) > len(a) and len(a) >= 3 and b[-len(a):] == a)


def clean(text):
    """Display cleanup only: fix spaces before punctuation, collapse spaces."""
    text = re.sub(r"\s+([,.;:?!])", r"\1", text)
    return " ".join(text.split())


def main():
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    primary = json.load(open(sys.argv[1], encoding="utf-8-sig"))
    second = json.load(open(sys.argv[2], encoding="utf-8"))["books"]
    out_dir = sys.argv[3]
    if len(primary) != 66 or len(second) != 66:
        sys.exit("expected 66 books in each source")

    books = []
    excluded = []
    total = 0
    for bi, (a, b) in enumerate(zip(primary, second)):
        chapters = []
        if len(a["chapters"]) != len(b["chapters"]):
            sys.exit("chapter count differs in " + a["name"])
        for ci, chap in enumerate(a["chapters"]):
            other = b["chapters"][ci]["verses"]
            verses = []
            for vi, text in enumerate(chap):
                total += 1
                ok = vi < len(other) and agrees(text, other[vi]["text"])
                if "…" in text:
                    ok = False
                if not ok:
                    excluded.append([bi + 1, ci + 1, vi + 1])
                verses.append(clean(text))
            chapters.append(verses)
        books.append({"name": a["name"], "chapters": chapters})

    bible = {
        "translation": "KJV",
        "note": "King James Version (public domain in the US). Built by tools/build_bible.py from two independent copies; verses in 'excluded' differ between them and are never played.",
        "books": books,
        "excluded": excluded,
    }
    os.makedirs(out_dir, exist_ok=True)
    with open(os.path.join(out_dir, "kjv.json"), "w", encoding="utf-8") as f:
        json.dump(bible, f, ensure_ascii=False, separators=(",", ":"))

    names = {b["name"]: i for i, b in enumerate(books)}
    excluded_set = {tuple(x) for x in excluded}
    daily = []
    seen = set()
    for line in open(os.path.join(HERE, "daily_refs.txt"), encoding="utf-8"):
        ref = line.strip()
        if not ref or ref in seen:
            continue
        seen.add(ref)
        m = re.match(r"^(.+) (\d+):(\d+)$", ref)
        if not m or m.group(1) not in names:
            sys.exit("bad reference: " + ref)
        bi, c, v = names[m.group(1)], int(m.group(2)), int(m.group(3))
        try:
            text = books[bi]["chapters"][c - 1][v - 1]
        except IndexError:
            sys.exit("missing reference: " + ref)
        n = len(text.split())
        if (bi + 1, c, v) in excluded_set:
            print("skip (sources differ):", ref)
            continue
        if not 5 <= n <= 45:
            print("skip (%d words):" % n, ref)
            continue
        daily.append({"book": bi + 1, "chapter": c, "verse": v})
    with open(os.path.join(out_dir, "daily.json"), "w", encoding="utf-8") as f:
        json.dump(daily, f, separators=(",", ":"))
    print("verses", total, "excluded", len(excluded), "daily", len(daily))


if __name__ == "__main__":
    main()
