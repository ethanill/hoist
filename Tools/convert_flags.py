#!/usr/bin/env python3
"""Flatten national-flag SVGs into the simple vector format the app draws.

usage: python3 -I Tools/convert_flags.py <svg-dir> <out-dir>

Every shape becomes one absolute path (M/L/C/Z only) in a space 1000 units high,
with transforms, <use>, inherited styles and percentages already resolved.
Path keys: d path, f fill, fa fill alpha, g gradient, s stroke, sa stroke alpha,
w stroke width, lc/lj/ml line cap, join, mitre limit, eo even-odd, c clip list.
"""
import json, math, os, re, sys
import xml.etree.ElementTree as ET

CODES = """ad ae af ag al am ao ar at au az ba bb bd be bf bg bh bi bj bn bo br bs bt bw by bz ca cd
cf cg ch ci cl cm cn co cr cu cv cy cz de dj dk dm do dz ec ee eg er es et fi fj fm fr ga gb gd ge gh
gm gn gq gr gt gw gy hn hr ht hu id ie il in iq ir is it jm jo jp ke kg kh ki km kn kp kr kw kz la lb
lc li lk lr ls lt lu lv ly ma mc md me mg mh mk ml mm mn mr mt mu mv mw mx my mz na ne ng ni nl no np
nr nz om pa pe pg ph pk pl pt pw py qa ro rs ru rw sa sb sc sd se sg si sk sl sm sn so sr ss st sv sy
sz td tg th tj tl tm tn to tr tt tv tz ua ug us uy uz va vc ve vn vu ws ye za zm zw ps xk tw""".split()

XLINK = "{http://www.w3.org/1999/xlink}href"
NAMED = dict(white="#ffffff", black="#000000", red="#ff0000", green="#008000", blue="#0000ff",
             yellow="#ffff00", gold="#ffd700", navy="#000080", maroon="#800000", silver="#c0c0c0",
             orange="#ffa500", gray="#808080", grey="#808080", brown="#a52a2a", purple="#800080", olive="#808000",
             tan="#d2b48c", lime="#00ff00", teal="#008080", aqua="#00ffff", cyan="#00ffff", crimson="#dc143c")
INHERIT = ["fill", "stroke", "stroke-width", "stroke-linecap", "stroke-linejoin", "stroke-miterlimit",
           "fill-rule", "clip-rule", "fill-opacity", "stroke-opacity", "color"]
NUM = re.compile(r"[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


def local(tag):
    return tag.split("}")[-1] if isinstance(tag, str) else ""


def mul(m, n):
    a, b, c, d, e, f = m
    A, B, C, D, E, F = n
    return (a*A+c*B, b*A+d*B, a*C+c*D, b*C+d*D, a*E+c*F+e, b*E+d*F+f)


def apply(m, x, y):
    return (m[0]*x+m[2]*y+m[4], m[1]*x+m[3]*y+m[5])


def parse_transform(s):
    m = (1, 0, 0, 1, 0, 0)
    for name, args in re.findall(r"(\w+)\s*\(([^)]*)\)", s or ""):
        v = [float(x) for x in NUM.findall(args)]
        if name == "matrix": t = tuple(v)
        elif name == "translate": t = (1, 0, 0, 1, v[0], v[1] if len(v) > 1 else 0)
        elif name == "scale": t = (v[0], 0, 0, v[1] if len(v) > 1 else v[0], 0, 0)
        elif name == "rotate":
            a = math.radians(v[0]); c, s_ = math.cos(a), math.sin(a)
            t = (c, s_, -s_, c, 0, 0)
            if len(v) == 3:
                t = mul(mul((1, 0, 0, 1, v[1], v[2]), t), (1, 0, 0, 1, -v[1], -v[2]))
        elif name == "skewX": t = (1, 0, math.tan(math.radians(v[0])), 1, 0, 0)
        elif name == "skewY": t = (1, math.tan(math.radians(v[0])), 0, 1, 0, 0)
        else: raise ValueError(name)
        m = mul(m, t)
    return m


def color(v, ctx):
    v = v.strip()
    if v in ("none", "transparent"): return None
    if v == "currentColor": return color(ctx.get("color", "#000"), {})
    if v.lower() in NAMED: return NAMED[v.lower()]
    if v.startswith("#"):
        h = v[1:]
        if len(h) == 3: h = "".join(c*2 for c in h)
        return "#" + h.lower()[:6]
    if v.startswith("rgb"):
        return "#" + "".join("%02x" % int(float(x)) for x in NUM.findall(v)[:3])
    raise ValueError("colour " + v)


def arc(x1, y1, rx, ry, phi, large, sweep, x2, y2):
    """SVG arc to cubic segments."""
    if rx == 0 or ry == 0 or (x1 == x2 and y1 == y2): return [("L", x2, y2)]
    rx, ry, phi = abs(rx), abs(ry), math.radians(phi)
    cp, sp = math.cos(phi), math.sin(phi)
    dx, dy = (x1-x2)/2, (y1-y2)/2
    xp, yp = cp*dx+sp*dy, -sp*dx+cp*dy
    lam = xp*xp/(rx*rx) + yp*yp/(ry*ry)
    if lam > 1: rx *= math.sqrt(lam); ry *= math.sqrt(lam)
    num = rx*rx*ry*ry - rx*rx*yp*yp - ry*ry*xp*xp
    k = math.sqrt(max(0, num/(rx*rx*yp*yp + ry*ry*xp*xp))) * (-1 if large == sweep else 1)
    cxp, cyp = k*rx*yp/ry, -k*ry*xp/rx
    cx, cy = cp*cxp-sp*cyp+(x1+x2)/2, sp*cxp+cp*cyp+(y1+y2)/2
    t1 = math.atan2((yp-cyp)/ry, (xp-cxp)/rx)
    dt = math.atan2((-yp-cyp)/ry, (-xp-cxp)/rx) - t1
    if sweep and dt < 0: dt += 2*math.pi
    if not sweep and dt > 0: dt -= 2*math.pi
    n = max(1, math.ceil(abs(dt)/(math.pi/2) - 1e-9))
    out, d = [], dt/n
    t = 4/3*math.tan(d/4)
    pt = lambda x, y: (cp*rx*x-sp*ry*y+cx, sp*rx*x+cp*ry*y+cy)
    for i in range(n):
        a, b = t1+i*d, t1+(i+1)*d
        p1 = pt(math.cos(a)-t*math.sin(a), math.sin(a)+t*math.cos(a))
        p2 = pt(math.cos(b)+t*math.sin(b), math.sin(b)-t*math.cos(b))
        out.append(("C", *p1, *p2, *pt(math.cos(b), math.sin(b))))
    return out


class PathReader:
    def __init__(self, s): self.s, self.i = s, 0
    def skip(self):
        while self.i < len(self.s) and self.s[self.i] in " \t\r\n,": self.i += 1
    def command(self):
        self.skip()
        if self.i < len(self.s) and self.s[self.i].isalpha():
            self.i += 1; return self.s[self.i-1]
    def more(self):
        self.skip(); return self.i < len(self.s) and not self.s[self.i].isalpha()
    def num(self):
        self.skip(); m = NUM.match(self.s, self.i)
        if not m: raise ValueError("number at %d: %r" % (self.i, self.s[self.i:self.i+20]))
        self.i = m.end(); return float(m.group())
    def flag(self):
        self.skip(); self.i += 1; return self.s[self.i-1] == "1"


def parse_path(s):
    r, out = PathReader(s), []
    x = y = sx = sy = 0.0; prev = None; ctrl = (0, 0)
    while True:
        cmd = r.command()
        if cmd is None: break
        first = True
        while first or (cmd not in "zZ" and r.more()):
            C, rel = cmd.upper(), cmd.islower()
            ox, oy = (x, y) if rel else (0, 0)
            if C == "Z":
                out.append(("Z",)); x, y = sx, sy
            elif C == "M":
                x, y = r.num()+ox, r.num()+oy; sx, sy = x, y
                out.append(("M", x, y)); cmd = "l" if rel else "L"
            elif C in "LHV":
                if C == "L": x, y = r.num()+ox, r.num()+oy
                elif C == "H": x = r.num()+ox
                else: y = r.num()+oy
                out.append(("L", x, y))
            elif C in "CS":
                if C == "C": a = (r.num()+ox, r.num()+oy)
                else: a = (2*x-ctrl[0], 2*y-ctrl[1]) if prev in ("C", "S") else (x, y)
                b = (r.num()+ox, r.num()+oy); x, y = r.num()+ox, r.num()+oy
                ctrl = b; out.append(("C", *a, *b, x, y))
            elif C in "QT":
                if C == "Q": q = (r.num()+ox, r.num()+oy)
                else: q = (2*x-ctrl[0], 2*y-ctrl[1]) if prev in ("Q", "T") else (x, y)
                nx, ny = r.num()+ox, r.num()+oy
                out.append(("C", x+2/3*(q[0]-x), y+2/3*(q[1]-y), nx+2/3*(q[0]-nx), ny+2/3*(q[1]-ny), nx, ny))
                ctrl = q; x, y = nx, ny
            elif C == "A":
                rx, ry, ph, la, sw = r.num(), r.num(), r.num(), r.flag(), r.flag()
                nx, ny = r.num()+ox, r.num()+oy
                out += arc(x, y, rx, ry, ph, la, sw, nx, ny); x, y = nx, ny
            else: raise ValueError(cmd)
            prev = C; first = False
    return out


def code_of(flag):
    return os.path.basename(flag.path)[:-4]


class Flag:
    def __init__(self, path):
        self.path = path
        self.root = ET.parse(path).getroot()
        self.ids = {e.get("id"): e for e in self.root.iter() if e.get("id")}
        self.css = {}
        for e in self.root.iter():
            if local(e.tag) == "style":
                for sel, body in re.findall(r"\.([\w-]+)\s*\{([^}]*)\}", e.text or ""):
                    self.css.setdefault(sel, {}).update(self.decl(body))
        vb = [float(x) for x in NUM.findall(self.root.get("viewBox"))]
        self.vw, self.vh = vb[2], vb[3]
        self.k = 1000/self.vh
        self.width = self.vw*self.k
        self.base = (self.k, 0, 0, self.k, -vb[0]*self.k, -vb[1]*self.k)
        self.paths, self.clips, self.clip_keys = [], [], {}
        self.warn = set()
        self.walk(self.root, self.base, {"fill": "#000"}, 1.0, [], root=True)

    @staticmethod
    def decl(s):
        return {k.strip(): v.strip() for k, _, v in (p.partition(":") for p in s.split(";")) if v}

    def attrs(self, e):
        a = dict(e.attrib)
        for c in (e.get("class") or "").split(): a.update(self.css.get(c, {}))
        a.update(self.decl(e.get("style") or ""))
        return a

    def length(self, v, axis):
        if v is None: return None
        n = float(NUM.match(v.strip()).group())
        if v.strip().endswith("%"):
            ref = {"x": self.vw, "y": self.vh, "d": math.hypot(self.vw, self.vh)/math.sqrt(2)}[axis]
            n *= ref/100
        return n

    def geometry(self, e, a):
        t = local(e.tag); L = self.length
        if t == "path": return parse_path(a.get("d", ""))
        if t == "rect":
            x, y = L(a.get("x"), "x") or 0, L(a.get("y"), "y") or 0
            w, h = L(a.get("width"), "x") or 0, L(a.get("height"), "y") or 0
            rx, ry = L(a.get("rx"), "x"), L(a.get("ry"), "y")
            rx = rx if rx is not None else (ry or 0); ry = ry if ry is not None else rx
            rx, ry = min(rx, w/2), min(ry, h/2)
            if not rx or not ry:
                return [("M", x, y), ("L", x+w, y), ("L", x+w, y+h), ("L", x, y+h), ("Z",)]
            return parse_path(f"M{x+rx} {y}H{x+w-rx}A{rx} {ry} 0 0 1 {x+w} {y+ry}V{y+h-ry}A{rx} {ry} 0 0 1 "
                              f"{x+w-rx} {y+h}H{x+rx}A{rx} {ry} 0 0 1 {x} {y+h-ry}V{y+ry}A{rx} {ry} 0 0 1 {x+rx} {y}Z")
        if t in ("circle", "ellipse"):
            cx, cy = L(a.get("cx"), "x") or 0, L(a.get("cy"), "y") or 0
            rx = L(a.get("r") if t == "circle" else a.get("rx"), "d" if t == "circle" else "x") or 0
            ry = rx if t == "circle" else (L(a.get("ry"), "y") or 0)
            if not rx or not ry: return []
            return parse_path(f"M{cx-rx} {cy}A{rx} {ry} 0 1 1 {cx+rx} {cy}A{rx} {ry} 0 1 1 {cx-rx} {cy}Z")
        if t in ("polygon", "polyline"):
            v = [float(x) for x in NUM.findall(a.get("points", ""))]
            p = list(zip(v[::2], v[1::2]))
            return [("M" if i == 0 else "L", *q) for i, q in enumerate(p)] + ([("Z",)] if t == "polygon" else [])
        if t == "line":
            return [("M", float(a.get("x1", 0)), float(a.get("y1", 0))), ("L", float(a.get("x2", 0)), float(a.get("y2", 0)))]
        return None

    @staticmethod
    def encode(segs, m):
        out = []
        for s in segs:
            pts = [apply(m, s[i], s[i+1]) for i in range(1, len(s), 2)]
            out.append(s[0] + " ".join(("%.2f" % v).rstrip("0").rstrip(".").replace("-0", "-0") for p in pts for v in p))
        return "".join(out)

    @staticmethod
    def is_lines(segs):
        """True when every subpath is a single straight line, so a fill would never show."""
        kinds = "".join(q[0] for q in segs)
        return re.fullmatch(r"(ML)+", kinds) is not None

    def bbox(self, segs):
        xs = [s[i] for s in segs for i in range(1, len(s), 2)]
        ys = [s[i] for s in segs for i in range(2, len(s), 2)]
        return min(xs), min(ys), max(xs), max(ys)

    def clip(self, ref, m, target_box):
        """Resolve a clip-path reference to an index in self.clips."""
        e = self.ids[re.search(r"#([^)'\"]+)", ref).group(1)]
        if e.get("clipPathUnits") == "objectBoundingBox":
            x0, y0, x1, y1 = target_box(); m = mul(m, (x1-x0, 0, 0, y1-y0, x0, y0))
        m = mul(m, parse_transform(e.get("transform")))
        parts = []
        def collect(node, mm, rule):
            a = self.attrs(node); mm = mul(mm, parse_transform(a.get("transform")))
            rule = a.get("clip-rule", rule); t = local(node.tag)
            if t == "use":
                mm = mul(mm, (1, 0, 0, 1, float(a.get("x", 0)), float(a.get("y", 0))))
                collect(self.ids[(a.get(XLINK) or a.get("href"))[1:]], mm, rule); return
            g = self.geometry(node, a)
            if g is None:
                for ch in node: collect(ch, mm, rule)
            elif g: parts.append((self.encode(g, mm), rule == "evenodd"))
        for ch in e: collect(ch, m, "nonzero")
        key = json.dumps(parts)
        if key not in self.clip_keys:
            self.clip_keys[key] = len(self.clips)
            item = {"d": "".join(p for p, _ in parts)}
            if any(eo for _, eo in parts): item["eo"] = 1
            self.clips.append(item)
        chain = [self.clip_keys[key]]
        if e.get("clip-path"): chain += self.clip(e.get("clip-path"), m, target_box)
        return chain

    def gradient(self, ref, m, segs):
        e = self.ids[re.search(r"#([^)'\"]+)", ref).group(1)]
        chain = [e]
        while chain[-1].get(XLINK): chain.append(self.ids[chain[-1].get(XLINK)[1:]])
        get = lambda k, d=None: next((c.get(k) for c in chain if c.get(k) is not None), d)
        stops = next(([s for s in c if local(s.tag) == "stop"] for c in chain
                      if any(local(s.tag) == "stop" for s in c)), [])
        box = get("gradientUnits", "objectBoundingBox") != "userSpaceOnUse"
        if box:
            x0, y0, x1, y1 = self.bbox(segs); m = mul(m, (x1-x0, 0, 0, y1-y0, x0, y0))
        m = mul(m, parse_transform(get("gradientTransform")))
        def n(k, d):
            v = get(k, d); f = float(NUM.match(v).group())
            if v.endswith("%"): f = f/100 * (1 if box else (self.vh if k in ("y1", "y2", "cy", "fy") else self.vw))
            return f
        def off(s):
            v = s.get("offset", "0"); f = float(NUM.match(v).group()); return f/100 if v.endswith("%") else f
        st = []
        for s in stops:
            a = self.attrs(s)
            st.append([round(off(s), 4), color(a.get("stop-color", "#000"), a), float(a.get("stop-opacity", 1))])
        g = {"m": [round(v, 5) for v in m], "st": st}
        if local(e.tag) == "linearGradient":
            g["l"] = [n("x1", "0"), n("y1", "0"), n("x2", "100%"), n("y2", "0")]
        else:
            cx, cy = n("cx", "50%"), n("cy", "50%")
            g["r"] = [cx, cy, n("r", "50%"), n("fx", str(cx)), n("fy", str(cy))]
        return g

    def walk(self, e, m, ctx, op, clips, root=False):
        t = local(e.tag)
        if t in ("defs", "clipPath", "linearGradient", "radialGradient", "style", "title", "desc", "metadata", ""):
            return
        a = self.attrs(e)
        if not root: m = mul(m, parse_transform(a.get("transform")))
        ctx = dict(ctx)
        for k in INHERIT:
            if k in a and a[k] != "inherit": ctx[k] = a[k]
        op *= float(a.get("opacity", 1))
        geo = self.geometry(e, a)
        if a.get("clip-path") and a["clip-path"] != "none":
            clips = clips + self.clip(a["clip-path"], m, lambda: self.bbox(geo))
        if t == "use":
            mm = mul(m, (1, 0, 0, 1, self.length(a.get("x"), "x") or 0, self.length(a.get("y"), "y") or 0))
            self.walk(self.ids[(a.get(XLINK) or a.get("href"))[1:]], mm, ctx, op, clips); return
        if t in ("g", "svg", "symbol", "a"):
            if t == "svg" and not root: self.warn.add("nested svg")
            for ch in e: self.walk(ch, m, ctx, op, clips)
            return
        if geo is None: self.warn.add(t); return
        if not geo: return
        p = {"d": self.encode(geo, m)}
        fill = ctx.get("fill", "#000")
        if fill.startswith("url"):
            g = self.gradient(fill, m, geo); p["g"] = g
            p["f"] = g["st"][len(g["st"])//2][1]
        else:
            c = color(fill, ctx)
            if c and not self.is_lines(geo): p["f"] = c
        fa = op*float(ctx.get("fill-opacity", 1))
        if "f" in p and fa < 0.999: p["fa"] = round(fa, 3)
        stroke = ctx.get("stroke", "none")
        sw = self.length(ctx.get("stroke-width", "1"), "d")
        if stroke.startswith("url"): self.warn.add("gradient stroke"); stroke = "#000"
        sc = color(stroke, ctx)
        if sc and sw:
            scale = math.sqrt(abs(m[0]*m[3]-m[1]*m[2]))
            sx, sy = math.hypot(m[0], m[1]), math.hypot(m[2], m[3])
            if max(sx, sy) > 1.15*min(sx, sy): self.warn.add("non-uniform stroke")
            p["s"] = sc; p["w"] = round(sw*scale, 3)
            sa = op*float(ctx.get("stroke-opacity", 1))
            if sa < 0.999: p["sa"] = round(sa, 3)
            if ctx.get("stroke-linecap", "butt") != "butt": p["lc"] = ctx["stroke-linecap"]
            if ctx.get("stroke-linejoin", "miter") != "miter": p["lj"] = ctx["stroke-linejoin"]
            ml = float(ctx.get("stroke-miterlimit", 4))
            if ml != 4: p["ml"] = ml
            if a.get("paint-order", "").startswith("stroke"): p["sf"] = 1
        if ctx.get("fill-rule") == "evenodd": p["eo"] = 1
        if clips: p["c"] = clips
        if "f" in p and "s" in p and p["f"] != p["s"] and p["w"] >= 20 and "g" not in p:
            # A thick outline in another colour is a stripe in its own right (Jamaica, South Africa).
            line = {k: v for k, v in p.items() if k not in ("f", "fa", "eo")}
            area = {k: v for k, v in p.items() if k in ("d", "f", "fa", "eo", "c")}
            print(f"  {code_of(self)}: split fill and outline at {len(self.paths)}")
            self.paths += [area, line]
        elif "f" in p or "s" in p: self.paths.append(p)


def main(src, out):
    os.makedirs(out, exist_ok=True); total = 0
    for code in CODES:
        f = Flag(os.path.join(src, code + ".svg"))
        doc = {"code": code, "w": round(f.width, 2), "h": 1000, "paths": f.paths}
        if f.clips: doc["clips"] = f.clips
        s = json.dumps(doc, separators=(",", ":")); total += len(s)
        with open(os.path.join(out, code + ".json"), "w") as fh: fh.write(s)
        if f.warn: print(code, sorted(f.warn))
    print(len(CODES), "flags,", round(total/1e6, 2), "MB")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
