#!/usr/bin/env python3
"""Turn Tools/content/*.txt into FlagData/flags.json, linking each meaning to shapes on the flag.

usage: python3 -I Tools/build_content.py <content-dir> <search-dir> <populations.txt> <art-dir> <report-dir> <out.json>

Entry format:
  @code|Name|Capital|Continent|Adopted
  One paragraph of history.
  - target | Title | Meaning
"target" is a comma-separated list of colour names, "emblem", or "-" for no highlight.

<search-dir> says what is on each flag, for the search box. See the notes at the top of its two files.
"""
import glob, json, os, re, sys
from fractions import Fraction

src, search_dir, populations, art_dir, report, out = sys.argv[1:7]
COLOR = json.load(open(os.path.join(report, "colors.json")))
SHARE = json.load(open(os.path.join(report, "shares.json")))
CONTINENTS = {"Africa", "Asia", "Europe", "North America", "South America", "Oceania"}
flags, errors = [], []


def ratio(w, h):
    """Height to width as flag books give it, e.g. 2:3."""
    f = Fraction(h/w).limit_denominator(40)
    if abs(float(f) - h/w) > 0.0012: f = Fraction(h/w).limit_denominator(300)
    return f"{f.numerator}:{f.denominator}"


# What the search box can name: words[section][name] = (other words, kinds)
words, section = {}, None
for l in open(os.path.join(search_dir, "words.txt"), encoding="utf-8"):
    l = l.strip()
    if not l or l.startswith("#"): continue
    if l.startswith("["): section = words.setdefault(l.strip("[]"), {}); continue
    name, also, kinds = [x.strip() for x in l.split("|")]
    if name in section: errors.append(f"words.txt: {name} twice")
    section[name] = ([x.strip() for x in also.split(",") if x.strip()], [x.strip() for x in kinds.split(",") if x.strip()])
colours, describing, things = words["colours"], words["describing"], words["things"]
for group in words.values():
    for name, (_, kinds) in group.items():
        errors += [f"words.txt: {name} is a kind of {k}, which is not listed" for k in kinds if k not in group]
COUNT = "zero one two three four five six seven eight nine ten eleven twelve thirteen fourteen".split()
COUNT = {w: str(i) for i, w in enumerate(COUNT) if i} | {"fifty": "50"}
MASS = {"writing", "Arabic writing", "coat of arms", "wheat", "sea", "sugar cane", "water"}


def everything(name, group):
    """A name, its other words, and the same for all it is a kind of."""
    found, todo = [], [name]
    while todo:
        n = todo.pop(0)
        found += [n] + group[n][0]
        todo += group[n][1]
    return list(dict.fromkeys(found))


def singular(w):
    if w == "fleurs-de-lis": return "fleur-de-lis"
    for end, to in (("leaves", "leaf"), ("branches", "branch"), ("crosses", "cross"), ("volcanoes", "volcano"), ("ies", "y"), ("s", "")):
        if w.endswith(end): return w[:-len(end)] + to
    return w


def element(text, code, on_flag):
    """ "two red cows" becomes the caption, the words that describe it and the words that name it."""
    ws = text.split()
    for i in range(len(ws)):
        for noun, many in ((" ".join(ws[i:]), False), (" ".join(ws[i:-1] + [singular(ws[-1])]), True)):
            if noun not in things: continue
            describes, own, last = [], [], None
            for w in ws[:i]:
                if w == "and": continue
                if w in COUNT: describes += [w, COUNT[w]]
                elif w in colours: own.append(w); describes += everything(w, colours)
                elif w in describing: describes += everything(w, describing)
                else: errors.append(f"{code}: '{w}' in '{text}' is not in words.txt")
            for c in own:
                if c not in on_flag: errors.append(f"{code}: '{text}', but there is no {c} on the flag (has {sorted(on_flag)})")
            if not many and noun not in MASS and not set(ws[:i]) & set(COUNT): describes += ["one", "1", "single", "lone"]
            if noun == "star" and "pointed" not in text and code != "au": describes += everything("five-pointed", describing)
            caption = re.sub(r"\b(%s) (?=(%s)\b)" % (("|".join(colours),) * 2), r"\1, ", text)
            return {"name": caption[0].upper() + caption[1:], "describes": describes, "names": everything(noun, things)}
    errors.append(f"{code}: '{text}' does not end with a thing from words.txt")


def shade(hex_, name):
    """Light and dark, where people would say so."""
    r, g, b = (int(hex_[i:i+2], 16) / 255 for i in (1, 3, 5))
    light = 0.3*r + 0.59*g + 0.11*b
    if name == "blue": return "light blue" if light >= 0.4 else "dark blue" if light <= 0.16 else name
    if name == "red" and r <= 0.7: return "dark red"
    if name == "green" and light <= 0.28: return "dark green"
    return name


def on_the_flag(code, art, listed):
    """The colours anyone would say the flag has, from its artwork, then the things on it."""
    def total(pairs):
        t = {}
        for c, share in pairs: t[shade(c, COLOR[c])] = t.get(shade(c, COLOR[c]), 0) + share
        return t
    seen, design = total(SHARE[code].items()), total((r["color"], r["area"]) for r in art["regions"])
    # Inside a coat of arms only the colours of listed things count, not outlines and shading.
    on_things = {n for n in seen if set(everything(n, colours)) & set(listed.replace(",", " ").split())}
    main = [n for n in seen if design.get(n, 0) >= 0.01 or (n in on_things and seen[n] >= 0.015)]
    found = [{"name": n, "describes": everything(n, colours), "names": []} for n in sorted(main, key=lambda n: (-seen[n], n))]
    used = {COLOR[p[k]] for p in art["paths"] for k in "fs" if p.get(k) in COLOR}
    return found + [e for e in (element(t.strip(), code, used) for t in listed.split(",")) if e]


listed = {}
for l in open(os.path.join(search_dir, "elements.txt"), encoding="utf-8"):
    if l.strip() and not l.startswith("#"):
        code, text = l.strip().split(": ", 1)
        if code in listed: errors.append(f"elements.txt: {code} twice")
        listed[code] = text

population = {}
for l in open(populations, encoding="utf-8"):
    if l.strip() and not l.startswith("#"):
        code, people = [x.strip() for x in l.split("|")[:2]]
        if code in population: errors.append(f"populations.txt: {code} twice")
        population[code] = int(people)

for path in sorted(glob.glob(os.path.join(src, "*.txt"))):
    for block in open(path, encoding="utf-8").read().split("\n@"):
        lines = [l.strip() for l in block.strip().lstrip("@").split("\n") if l.strip()]
        code, name, capital, continent, adopted = lines[0].split("|")
        art = json.load(open(os.path.join(art_dir, code + ".json")))
        emblem, paths = set(art.get("emblem", [])), art["paths"]
        if continent not in CONTINENTS: errors.append(f"{code}: continent {continent}")
        history = [l for l in lines[1:] if not l.startswith("- ")]
        if len(history) != 1: errors.append(f"{code}: {len(history)} history paragraphs")
        parts = []
        for l in lines[1:]:
            if not l.startswith("- "): continue
            target, title, text = [x.strip() for x in l[2:].split(" | ")]
            hit, hexes = set(), set()
            for t in [x.strip() for x in target.split(",")]:
                if t == "-": continue
                if t == "emblem": found = emblem
                else:
                    match = {(i, p[k]) for i, p in enumerate(paths) for k in "fs" if COLOR.get(p.get(k)) == t}
                    match = {m for m in match if m[0] not in emblem} or match
                    found = {i for i, _ in match}; hexes |= {c for _, c in match}
                if not found: errors.append(f"{code}: no '{t}' on the flag (has {sorted({COLOR[p.get('f', p.get('s'))] for p in paths})}, emblem {bool(emblem)})")
                hit |= found
            part = {"title": title, "text": text, "paths": sorted(hit)}
            if hexes: part["colors"] = sorted(hexes)
            parts.append(part)
        if not 1 <= len(parts) <= 7: errors.append(f"{code}: {len(parts)} parts")
        if code not in listed: errors.append(f"{code}: not in elements.txt"); listed[code] = "stripe"
        flags.append({"code": code, "name": name, "capital": capital, "continent": continent, "adopted": adopted, "population": population.get(code, 0),
                      "ratio": ratio(art["w"], art["h"]), "aspect": round(art["w"]/art["h"], 4),
                      "history": history[0], "parts": parts, "elements": on_the_flag(code, art, listed[code])})

have = {f["code"] for f in flags}
want = {f[:-5] for f in os.listdir(art_dir)}
if have != set(population): errors.append(f"populations.txt: code mismatch {have ^ set(population)}")
if have != want or len(flags) != len(have): errors.append(f"code mismatch: {have ^ want}, {len(flags)} entries")
for e in errors: print("ERROR", e)
if errors: sys.exit(1)
json.dump(flags, open(out, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
words = sum(len((f["history"] + " ".join(p["text"] for p in f["parts"])).split()) for f in flags)
print(f"{len(flags)} entries, {words} words, {sum(len(f['parts']) for f in flags)} meanings, {sum(bool(e['names']) for f in flags for e in f['elements'])} things to search for")
