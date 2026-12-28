#!/usr/bin/env python3
"""Turn Tools/sources.txt into FlagData/sources.json, the words and sources of the About page.

usage: python3 -I Tools/build_sources.py Tools/sources.txt FlagData/flags.json FlagData/sources.json
"""
import json, sys
from urllib.parse import quote

src, flags_json, out = sys.argv[1:4]
want = [f["code"] for f in json.load(open(flags_json, encoding="utf-8"))]
words, by, main, flags, errors, code = [], None, [], {}, [], None


def link(title, url):
    if not url.startswith("https://") or " " in url: errors.append(f"bad address: {url}")
    return {"title": title, "url": url}


for n, l in enumerate(open(src, encoding="utf-8"), 1):
    l = l.strip()
    if not l or l.startswith("#"): continue
    bits = [b.strip() for b in l[1:].split("|")]
    try:
        if l[0] == "=":
            title, text, *more = bits
            words.append({"title": title, "text": text} | ({"link": link(*more)} if more else {}))
        elif l[0] == ">":
            what, name, url = bits
            by = link(name, url) | {"about": what}
        elif l[0] == "*":
            title, what, url = bits
            main.append(link(title, url) | {"about": what})
        elif l[0] == "@":
            code, article = bits
            if code in flags: errors.append(f"line {n}: {code} twice")
            flags[code] = [link("Wikipedia", "https://en.wikipedia.org/wiki/" + quote(article.replace(" ", "_"), safe="()"))]
        elif l == "fotw":
            flags[code].append(link("Flags of the World", f"https://www.crwflags.com/fotw/flags/{code}.html"))
        elif l[0] == "-":
            flags[code].append(link(*bits))
        else: errors.append(f"line {n}: {l}")
    except (ValueError, TypeError): errors.append(f"line {n}: {l}")

if not words or not by or not main: errors.append("the page has no words, no maker, or no main sources")
errors += [f"no sources for {c}" for c in want if c not in flags] + [f"no flag {c}" for c in flags if c not in want]
for e in errors: print("ERROR", e)
if errors: sys.exit(1)
json.dump({"about": words, "by": by, "main": main, "flags": {c: flags[c] for c in want}}, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
print(f"{len(words)} passages, {len(main)} main sources, {sum(map(len, flags.values()))} links for {len(flags)} flags")
