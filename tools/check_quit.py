#!/usr/bin/env python3
"""The star's right click holds 'Quit Star' alone and it stops only the Star (SQ1, 23.12.2026; v21: the menu became a page).
Reads the source; exit 0 = yes. The page itself: tests/page_test.cjs."""
import os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
src = open(os.path.join(ROOT, "app/main.swift")).read()
bad = []
items = re.findall(r"addItem\((.*)$", src, re.M)
if len(items) != 1 or not items[0].startswith('withTitle: "Quit Star", action: #selector(quitStar)') \
        or "func quitStar() { NSApp.terminate(nil) }" not in src:
    bad.append("the right click holds " + repr(items))
if "quitEverything" in src or "quitAll" in src:
    bad.append("the quit-everything code is still there")
print("RED: " + "; ".join(bad) if bad else "GREEN: the right click is 'Quit Star' alone and it quits the Star alone")
sys.exit(1 if bad else 0)
