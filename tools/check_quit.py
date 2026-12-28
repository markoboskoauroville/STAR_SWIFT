#!/usr/bin/env python3
"""The star's right click holds 'Quit Star' alone and it stops only the Star (SQ1, 23.12.2026; v21: the menu became a page).
v26 (ST20d, his word 26.12.2026: "If the application is running, start becomes stop"): one call quits an app, POST /api/quit,
of one row's key, with the app's own quit, and only the ID card's button makes it.
Reads the source; exit 0 = yes. The page itself: tests/page_test.cjs."""
import glob, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = open(os.path.join(ROOT, "app/main.swift")).read()
bad = []
items = re.findall(r"addItem\((.*)$", src, re.M)
if len(items) != 1 or not items[0].startswith('withTitle: "Quit Star", action: #selector(quitStar)') \
        or "func quitStar() { NSApp.terminate(nil) }" not in src:
    bad.append("the right click holds " + repr(items))
if "quitEverything" in src or "quitAll" in src:
    bad.append("the quit-everything code is still there")
app = "".join(re.sub(r"(^|\s)//.*", "", l) for f in sorted(glob.glob(os.path.join(ROOT, "app/*.swift"))) for l in open(f))
web = "".join(re.sub(r"(^|\s)//.*", "", l) for l in open(os.path.join(ROOT, "web/index.html")))
def once(what, text, n=1):
    if text.count(what) != n: bad.append("%r is there %d times, not %d" % (what, text.count(what), n))
once('case ("POST", "/api/quit"):', app); once("/api/quit", app)
once("func quitApp(_ r: Row)", app); once("quitApp(", app, 2)          # its own line and the one call, in /api/quit
if not re.search(r'"/api/quit"\):\s*guard let r = star\.rows\.first\(where: \{ \$0\.key == ask\?\["key"\] as\? String \}\)[^\n]*\n[^\n]*\n[^\n]*star\.quitApp\(r\)', app):
    bad.append("/api/quit does not take one row's key")
if not re.search(r"func quitApp\(_ r: Row\)[^\n]*\n[^}]*running\(r\)[^}]*\{ a in a\.terminate\(\) \}", app): bad.append("quitApp is not the app's own quit")
once("/api/quit", web)
if not re.search(r'\$\("start"\)\.onclick = [^\n]*\n?[^\n]*"/api/quit"', web): bad.append("the page quits from elsewhere than the card's button")
card = re.search(r'<article id="card".*?</article>', web, re.S)
if not card or 'id="start"' not in card.group(0): bad.append("the button is not on the card")
print("RED: " + "; ".join(bad) if bad else "GREEN: the right click is 'Quit Star' alone and it quits the Star alone; one app is quit by its card's button alone")
sys.exit(1 if bad else 0)
