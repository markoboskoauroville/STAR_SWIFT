#!/usr/bin/env python3
"""One orange in the Star, the kit's accent (ST20g, 26.12.2026). Exit 0 = yes.
Orange-like = hue 15 to 45 degrees, saturation and value both at least 0.35 (so the near-black brown page and the
greys are no orange). Every colour written in app/ and web/ as a hex, rgb(), NSColor numbers or an orange's name
must be outside that range or be the COPPER kit's --ac; the resting star in the menu bar is painted with it."""
import colorsys, glob, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
KIT = os.path.expanduser("~/Developer/MANTRA_PRODUCTION_DESIGN_GUIDE/kit/mantra.css")
ac = re.search(r"--ac:\s*#([0-9a-fA-F]{6})", open(KIT).read()).group(1).lower()
NAMES = r"\b(?:systemOrange|systemBrown)\b|(?<![\w-])\.(?:orange|brown)\b(?!\s*[=(\w])|\b(?:NSColor|Color)\.(?:orange|brown)\b|:\s*(?:orange|darkorange|orangered|coral|chocolate|peru)\b"
NUM = r"(0x[0-9a-fA-F]+|[\d.]+)(\s*/\s*255(?:\.0)?)?"

def num(v, over):
    n = int(v, 16) if v.startswith("0x") else float(v)
    return n / 255 if over else n

def orange(r, g, b):
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    return 15 <= h * 360 <= 45 and s >= 0.35 and v >= 0.35

def found(line):
    for h in re.findall(r"(?:#|%23)([0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3})(?![0-9a-zA-Z])", line):
        x = "".join(c * 2 for c in h) if len(h) == 3 else h[:6]
        if x.lower() != ac and orange(*(int(x[i:i + 2], 16) / 255 for i in (0, 2, 4))): yield "#" + h
    for m in re.finditer(r"rgba?\(\s*(\d+)[\s,]+(\d+)[\s,]+(\d+)", line):
        c = [int(v) for v in m.groups()]
        if "%02x%02x%02x" % tuple(c) != ac and orange(*(v / 255 for v in c)): yield m.group(0) + ")"
    for m in re.finditer(r"red:\s*%s\s*,\s*green:\s*%s\s*,\s*blue:\s*%s" % (NUM, NUM, NUM), line):
        g = m.groups(); c = [num(g[i], g[i + 1]) for i in (0, 2, 4)]
        if "%02x%02x%02x" % tuple(round(v * 255) for v in c) != ac and orange(*c): yield m.group(0)
    for m in re.finditer(NAMES, line): yield m.group(0).strip()

bad = []
for f in sorted(glob.glob(ROOT + "/app/*.swift") + glob.glob(ROOT + "/web/**/*", recursive=True)):
    if not os.path.isfile(f): continue
    for n, line in enumerate(open(f, errors="replace"), 1):
        if f.endswith(".swift"): line = re.sub(r"(^|\s)//.*", "", line)
        bad += ["%s:%d %s" % (os.path.relpath(f, ROOT), n, c) for c in found(line)]
# the resting star in the menu bar is that orange (his word, 26.12.2026); red and green stay for a macro
if not re.search(r"let ink = tint == \"red\".*?: tint == \"green\".*?\n\s*: Ink\.orange\n", open(ROOT + "/app/main.swift").read(), re.S):
    bad.append("app/main.swift: the resting menu bar star is not Ink.orange")
if not re.search(r"static let orange = NSColor\(srgbRed: 0x%s/255, green: 0x%s/255, blue: 0x%s/255" % (ac[:2].upper(), ac[2:4].upper(), ac[4:].upper()), open(ROOT + "/app/TopRow.swift").read()):
    bad.append("app/TopRow.swift: Ink.orange is not the kit's #" + ac)
print("RED: not the kit's orange #%s: %s" % (ac, "; ".join(bad)) if bad else "GREEN: the only orange is the kit's #" + ac)
sys.exit(1 if bad else 0)
